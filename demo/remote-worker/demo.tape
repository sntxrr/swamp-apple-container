# A swamp worker in an Apple container, running a step for swamp serve.
# Render from this directory:  vhs demo.tape
# Setup and teardown run hidden, so no token or local path is recorded.

Output demo.gif
Output demo.mp4

Require swamp
Require container
Require vhs

Set Shell bash
Set FontSize 16
Set Width 1680
Set Height 920
Set Padding 24
Set Theme "Catppuccin Mocha"
Set WindowBar Colorful
Set TypingSpeed 40ms
Set Framerate 24
Set WaitPattern /^\$$/
Set WaitTimeout 120s

Hide
Type `export PS1='$ '; ./teardown.sh >/dev/null 2>&1; ./setup.sh >/dev/null && cd "${TMPDIR%/}/swamp-worker-demo" && source demo.env && echo "SETUP"-OK`
Enter
Wait+Screen@300s /SETUP-OK/
Type "clear"
Enter
Show

Type "# swamp serve is running on this Mac (TLS, token auth). No workers yet:"
Enter
Type "swamp worker list --server $SERVE"
Sleep 300ms
Enter
Wait
Sleep 2.5s

Type "# Start a worker in an Apple container, with @sntxrr/apple-container"
Enter
Type "cat workflows/workflow-worker-up.yaml"
Sleep 300ms
Enter
Sleep 7s
Ctrl+L

Type "swamp workflow run worker-up"
Sleep 300ms
Enter
Wait
Sleep 3s
Ctrl+L

Type "container list"
Sleep 300ms
Enter
Sleep 2s
Type "swamp worker list --server $SERVE"
Sleep 300ms
Enter
Wait
Sleep 4s
Ctrl+L

Type "# Placement: serve sends this workflow to a worker labelled runtime=apple-container"
Enter
Type "grep -A1 '^labels' workflows/workflow-hello-container.yaml"
Sleep 300ms
Enter
Sleep 2.5s
Type "swamp workflow run hello-container --server $SERVE"
Sleep 300ms
Enter
Wait
Sleep 7s

Hide
Type "cd - >/dev/null && ./teardown.sh >/dev/null 2>&1; echo 'DONE'-OK"
Enter
Wait+Screen@120s /DONE-OK/
