### From a DMG

1. Download the latest MagSleep DMG from the [Releases](https://github.com/realAbitbol/MagSleep/releases) page.
2. Open the DMG and drag **MagSleep** into **Applications**.
3. Launch MagSleep. Because the helper is not installed yet, it opens the **Welcome to MagSleep** onboarding window: pick **Sleep Mode** or **Always Off**, optionally enable **Launch at Login**, then click **Install & Start** (asks for your admin password once).
4. After installation the app stays in the menu bar; you can switch between **Sleep Mode**, **Night Schedule**, and **Always Off** from the menu bar icon at any time. Mode items stay disabled until the helper is installed and running.

> [!IMPORTANT]
> MagSleep is **ad-hoc signed, not notarized** (notarization requires a paid Apple Developer Program membership). macOS therefore quarantines the downloaded app, and Gatekeeper may block the first launch. This is expected — unblock it with one of the methods below.

### If Gatekeeper blocks the app or the DMG

When you first try to open a downloaded MagSleep, macOS may show one of these dialogs:

- *"MagSleep cannot be opened because the developer cannot be verified."*
- *"MagSleep cannot be opened because it is not from an identified developer."*
- *"MagSleep-1.5.4.dmg cannot be opened because it was not downloaded from the App Store."*

Try these in order — stop as soon as one works:

**Method A — right-click → Open (easiest)**
1. Open **Finder** and go to **Applications**.
2. **Right-click** (or Control-click) **MagSleep**, then choose **Open**.
3. Click **Open** in the confirmation dialog.
4. MagSleep launches and is allowed to open from then on.

**Method B — System Settings → Open Anyway**
1. After a first blocked attempt, open **System Settings → Privacy & Security**.
2. Scroll down to the **Security** section.
3. Next to *"MagSleep was blocked from use…"* click **Open Anyway** and confirm with Touch ID or your password.

**Method C — the DMG itself won't open**
If the error happens while opening the DMG, unblock the DMG file first, then open it again:

```bash
xattr -d com.apple.quarantine ~/Downloads/MagSleep-1.5.4.dmg
```

**Method D — remove the quarantine flag (most reliable)**
If the app was already copied into Applications, remove the quarantine flag directly:

```bash
xattr -dr com.apple.quarantine /Applications/MagSleep.app
```

Then launch MagSleep normally. To confirm it's unblocked:

```bash
xattr -l /Applications/MagSleep.app | grep quarantine
```

No output means the flag is gone and Gatekeeper will no longer block it.

> [!NOTE]
> - Removing the quarantine flag is safe: MagSleep is open source and built locally from this repository.
> - Gatekeeper exceptions work best when the app lives in `/Applications`. If it still won't open, move it there and retry Method A or B.

### Updating

- **Automatic**: Sparkle checks the appcast every 12 hours and offers new app versions when one is available.
- **Manual**: click **Check for Updates…** in the menu bar to check right now.
- App updates are downloaded and installed **in-place by Sparkle** (no DMG, no need to reinstall), then the app relaunches.
- If the helper itself changed, MagSleep shows an **Update Helper…** menu item (and a launch prompt) because updating the helper needs your admin password once.
- If you ever reinstall from a fresh DMG instead, macOS may block it again — see the Gatekeeper guide above.

### Uninstalling

**From the app:** **Uninstall MagSleep…** → confirm → admin password.

That restores macOS LED control, unloads and deletes the helper and LaunchDaemon, removes `MagSleep.app` and the user preferences/caches/logs, turns off Launch at Login, and quits.

**From the terminal:**

```bash
sudo launchctl bootout system/com.magsleep.helper 2>/dev/null || true
sudo /Library/PrivilegedHelperTools/com.magsleep.helper --reset
sudo rm -f /Library/PrivilegedHelperTools/com.magsleep.helper
sudo rm -f /Library/LaunchDaemons/com.magsleep.helper.plist
sudo rm -f /var/run/magsleep.sock
sudo rm -rf /Library/Preferences/MagSleep
sudo rm -rf /Library/Logs/MagSleep
sudo rm -rf /tmp/magsleep
sudo rm -f /var/run/magsleep-install.lock
sudo rm -rf /Applications/MagSleep.app
defaults delete com.magsleep.MagSleep 2>/dev/null || true
rm -f ~/Library/Preferences/com.magsleep.MagSleep.plist
rm -rf ~/Library/Logs/MagSleep ~/Library/Caches/com.magsleep.MagSleep ~/Library/HTTPStorages/com.magsleep.MagSleep
rm -rf ~/Library/Saved\ Application\ State/com.magsleep.MagSleep.savedState
rm -rf ~/Library/Application\ Support/MagSleep
```

Terminal-only cleanup cannot remove the `SMAppService` Launch at Login registration; turn it off from **System Settings → General → Login Items** or use **Uninstall MagSleep…** in the app. Also remove `/Library/PrivilegedHelperTools/.magsleep-stage.*` if a previously interrupted install left one behind.
