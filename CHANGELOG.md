# Changelog

## 1.0.5 - 2027-01-01

- The QuickApp now has a fixed UUID, so other QuickApps can find it whatever it is called. Nothing else is changed

## 1.0.4 - 2027-01-01

- Fixed: several controls never appeared on the HC3 web page unless they were visible when the page was loaded. The web page never shows a row that was hidden at that time, so rows are now always there and only their contents change. Checked on a real HC3 in demo mode
- Cleaning mode, water and passes are chosen with buttons, where the chosen one is filled. Start, Pause and Dock show what the robot is doing
- The code is sent when the sixth digit is entered
- Messages disappear when another tab is opened

## 1.0.3 - 2027-01-01

- Fixed: on the HC3 web page, a shared row could show the contents of the page before. HC3 does not update hidden elements, so rows are now opened before their contents are sent
- The open tab is now filled when chosen, drawn by HC3 itself. The colour used in the version before was not shown on the web page
- Shorter tab names, so they are not cut off

## 1.0.2 - 2027-01-01

- The open tab is shown with a colour instead of a dot, so buttons keep the same size
- "Empty dustbin" has its own row, so long texts fit in every language

## 1.0.1 - 2027-01-01

- Fixed large empty areas on HC3: hidden rows no longer take up space on any page
- Messages are now shown at the bottom, so buttons do not move when one appears

## 1.0.0 - 2027-01-01

First release. Developed with a simulated robot; not yet tested with a real one.

- Guided sign-in with e-mail code and built-in keypad
- Graphical dashboard, room cleaning, routines, dock functions and maintenance status
- English, Danish, Swedish, Norwegian, German and Polish
- Child devices, scene events and an API for other QuickApps
- Demo mode
