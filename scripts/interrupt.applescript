#!/usr/bin/env osascript
-- whipunish: Esc + paste a single-line SNAP payload into the focused app.
-- Focus must be the Cursor `agent` TUI, not a bare zsh prompt.
-- Requires Accessibility for the app running this script.
on run argv
	if (count of argv) < 1 then error "Usage: interrupt.applescript /path/to/payload.txt"
	set payloadPath to item 1 of argv
	-- First non-empty line only — never multiline-paste into a shell.
	set payload to do shell script "grep -m1 -v '^[[:space:]]*$' " & quoted form of payloadPath & " | tr -d '\\r'"

	set the clipboard to payload

	tell application "System Events"
		set frontName to name of first application process whose frontmost is true
	end tell

	-- Esc: stop generation in Cursor CLI
	tell application "System Events" to key code 53
	delay 0.5
	tell application "System Events"
		keystroke "v" using command down
		delay 0.2
		key code 36 -- Return
	end tell

	return frontName
end run
