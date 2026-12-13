package com.learningischange.tidbitstrivia.data

import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File

/**
 * The networked night host builds its questions with [buildNightQuestions] straight
 * from the round plan. The shape sets load lazily (Decision 049 / the vc85 OOM), so a
 * builder that pulls without loading gets an EMPTY set, falls through to the Classic
 * backstop, and ships plain four-choice questions under "Put Them In Order", "Name It"
 * and "Name As Many" — every build green, the round silently wrong.
 */
class NightQuestionsTest {

    private fun assetsDir(): File {
        var dir: File? = File("").absoluteFile
        val rel = "android/app/src/main/assets"
        while (dir != null && !File(dir, rel).exists()) dir = dir.parentFile
        return File(requireNotNull(dir) { "cannot find $rel" }, rel)
    }

    @Before fun setUp() {
        val dir = assetsDir()
        JsonQuestionSet.testAssetOpener = { File(dir, it).inputStream() }
    }

    @After fun tearDown() { JsonQuestionSet.testAssetOpener = null }

    @Test
    fun `shaped night rounds come from their own set, not the Classic backstop`() = runTest {
        // Nothing has touched these sets in this process — exactly the host's case
        // when nobody played a solo round of that shape first.
        val plan = listOf("ordering" to 4, "typeAnswer" to 4, "enumerate" to 2)
        val qs = buildNightQuestions(plan, "mixed", emptySet())
        assertEquals(10, qs.size)
        qs.filter { it.roundIndex == 0 }.forEach { assertNotNull("ordering round: ${it.prompt}", it.ordering) }
        qs.filter { it.roundIndex == 1 }.forEach { assertNotNull("typeAnswer round: ${it.prompt}", it.accepted) }
        qs.filter { it.roundIndex == 2 }.forEach { assertNotNull("enumerate round: ${it.prompt}", it.enumerate) }
    }

    @Test
    fun `every hosted plan names round kinds the night knows`() {
        val plans = Night.presets.map { it.name to it.rounds } + ("tidbits_night_host hook" to Night.hookPlan)
        for ((name, rounds) in plans) for ((kind, _) in rounds) {
            assertTrue("$name: unknown round kind '$kind'", kind in Night.kinds)
            assertTrue("$name: no title for '$kind'", Night.roundTitle.containsKey(kind))
        }
    }
}
