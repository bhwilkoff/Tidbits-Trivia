package com.learningischange.tidbitstrivia.ui

import android.content.Intent
import com.learningischange.tidbitstrivia.ui.theme.*
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.learningischange.tidbitstrivia.data.Store
import com.learningischange.tidbitstrivia.notifications.PushTokens
import kotlinx.coroutines.launch
import com.learningischange.tidbitstrivia.ui.theme.Ink
import com.learningischange.tidbitstrivia.ui.theme.Pops

// Full Settings (parity with iOS SettingsView): feedback / gameplay /
// appearance / data / about. Reached from the Home gear.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(store: Store, dynamicColor: Boolean, onDynamicColor: (Boolean) -> Unit,
                   appearance: Appearance = Appearance.SYSTEM, onAppearance: (Appearance) -> Unit = {},
                   onProfile: () -> Unit = {}) {
    val context = LocalContext.current
    var haptics by remember { mutableStateOf(store.hapticsEnabled()) }
    var review by remember { mutableStateOf(store.reviewEnabled()) }
    var relaxed by remember { mutableStateOf(store.relaxedTimer()) }
    val tv = isTv()
    var dyn by remember { mutableStateOf(dynamicColor) }
    var confirmReset by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    var reminders by remember { mutableStateOf(store.remindersEnabled()) }
    val scope = rememberCoroutineScope()
    var resetSeenDone by remember { mutableStateOf(false) }
    val version = remember {
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull() ?: "—"
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).readable().padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text("Settings", fontSize = 30.sp, fontWeight = FontWeight.Black)

        // DARK-MODE-DESIGN §7 / ANDROID-DESIGN §6.6: Appearance leads Settings. Not on TV,
        // which is always dark (D7, the tvOS rule).
        if (!tv) {
            Section("Appearance")
            SettingsCard {
                Column(Modifier.padding(16.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("System follows your device. Pick Light or Dark to keep Tidbits one way.",
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), fontSize = 13.sp)
                    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                        Appearance.entries.forEachIndexed { i, a ->
                            SegmentedButton(
                                selected = appearance == a,
                                onClick = { onAppearance(a) },
                                shape = SegmentedButtonDefaults.itemShape(i, Appearance.entries.size),
                                modifier = Modifier.heightIn(min = 48.dp),
                            ) { Text(a.label, maxLines = 1, softWrap = false) }
                        }
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                ToggleRow("Use system colors", "Tint the app with your wallpaper palette (Material You).", dyn) { dyn = it; onDynamicColor(it) }
            }
        }

        val profile = com.learningischange.tidbitstrivia.data.PlayerIdentity.profile
        ActionRow(profile?.name ?: "Your Profile",
            profile?.let { "Rating ${it.rating.value.toInt()} · ${it.streak.current}-day streak · tap to view" }
                ?: "Your portable Tidbits identity") { onProfile() }

        Section("Feedback")
        ToggleRow("Haptics", "Buzz on correct and wrong answers.", haptics) { haptics = it; store.setHapticsEnabled(it) }

        Section("Gameplay")
        ToggleRow("Review questions", "Re-ask questions you've missed, spaced out, so they stick. Off = only new questions.", review) { review = it; store.setReviewEnabled(it) }

        // Decision 065: twice the clock in solo play, never more points.
        ToggleRow("Relaxed timer", "Twice the time on every question in solo games, for big text, a screen reader, or just a slower pace. The extra time never adds points. The Daily, Time Attack, CPU, online and duel matches, and live games keep their clocks.", relaxed) {
            relaxed = it; store.setRelaxedTimer(it)
        }


        Section("Notifications")
        // The in-app opt-out push has to have (docs/PUSH-CONTRACT.md; App Store 4.5.4's
        // rule, applied on Play too). Turning it off deletes the token node, which is what
        // actually stops a send — a local flag would leave the cron still reminding you.
        ToggleRow("Daily reminder", "One notification a day, only if you haven't played your Daily yet.",
            reminders) { want ->
            reminders = want
            if (want) {
                (context as? android.app.Activity)?.let { PushTokens.requestIfNeeded(it) }
                scope.launch { PushTokens.uploadTokenIfAllowed(context) }
            } else scope.launch { PushTokens.disable() }
            store.setRemindersEnabled(want)
        }

        Section("Account")
        ActionRow("Delete Account", "Permanently remove your profile, rating, streak and board entries.",
            destructive = true) { confirmDelete = true }

        Section("Data")
        ActionRow("Reset Seen Questions", if (resetSeenDone) "Done — every question is back in rotation." else "Re-open the whole question bank from the start.") {
            store.resetSeen(); resetSeenDone = true
        }
        ActionRow("Reset All Records", "Erase every score, streak, and stat. Can't be undone.", destructive = true) { confirmReset = true }

        Section("About")
        SettingsCard {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Version", fontWeight = FontWeight.Bold); Text(version, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
                Text("Questions from Wikipedia", color = accentText(Pops.blue), fontWeight = FontWeight.Bold,
                    modifier = Modifier.clickable {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.wikipedia.org"))) }
                    })
                Text("Content from Wikipedia, available under CC BY-SA. Tidbits is a learning game — every question is a door to learn more.",
                    fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
            }
        }
        Spacer(Modifier.height(24.dp))
    }

    if (confirmDelete) DeleteAccountConfirm(store) { confirmDelete = false }

    if (confirmReset) {
        AlertDialog(
            onDismissRequest = { confirmReset = false },
            title = { Text("Reset all records?") },
            text = { Text("This erases every score, streak, calibration, and stat. It can't be undone.") },
            confirmButton = { TextButton(colors = linkButtonColors(), onClick = { store.resetAllRecords(); confirmReset = false }) { Text("Reset", color = accentText(Pops.coral)) } },
            dismissButton = { TextButton(colors = linkButtonColors(), onClick = { confirmReset = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Section(title: String) =
    Text(title, fontWeight = FontWeight.Bold, fontSize = 18.sp, modifier = Modifier.padding(top = 6.dp).semantics { heading() })

@Composable
private fun ToggleRow(title: String, blurb: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    SettingsCard {
        // The whole row is the switch (one TalkBack stop: title, blurb, on/off; a 48dp+ target).
        Row(Modifier.toggleable(value = checked, role = Role.Switch, onValueChange = onChange).padding(16.dp).fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text(title, fontWeight = FontWeight.Bold)
                Text(blurb, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), fontSize = 13.sp)
            }
            Switch(checked = checked, onCheckedChange = null)
        }
    }
}

@Composable
private fun ActionRow(title: String, blurb: String, destructive: Boolean = false, onClick: () -> Unit) {
    SettingsCard(onClick = onClick) {
        Row(Modifier.padding(16.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, fontWeight = FontWeight.Bold, color = if (destructive) Pops.coral else MaterialTheme.colorScheme.onSurface)
                Text(blurb, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), fontSize = 13.sp)
            }
        }
    }
}

@Composable
private fun SettingsCard(onClick: (() -> Unit)? = null, content: @Composable () -> Unit) {
    val m = Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable { onClick() } else Modifier)
    Surface(shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surface, border = BorderStroke(2.5.dp, Edge), modifier = m) { content() }
}
