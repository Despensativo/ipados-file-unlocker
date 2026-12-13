#!/bin/sh
#
# Automated regression test suite for ipados-file-unlocker.sh
# Runs real POSIX sh/dash and real macOS BSD chflags/chmod against
# temporary test fixtures, with lightweight a-Shell shims for
# pickFolder and showmarks.
#

set -u

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
TARGET_SCRIPT="$SCRIPT_DIR/ipados-file-unlocker.sh"

PASS_COUNT=0
FAIL_COUNT=0
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/ipados-unlocker-test.XXXXXX")"

cleanup() {
    if [ -n "${TEST_ROOT:-}" ] && [ -d "$TEST_ROOT" ]; then
        chflags -R nouchg "$TEST_ROOT" 2>/dev/null || true
        chmod -R u+rwX "$TEST_ROOT" 2>/dev/null || true
        chflags -R nouchg "$TEST_ROOT" 2>/dev/null || true
        chmod -R u+rwX "$TEST_ROOT" 2>/dev/null || true
        rm -rf "$TEST_ROOT"
    fi
}
trap cleanup EXIT INT TERM

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n' "$1"
    if [ -n "${2:-}" ]; then
        printf '      %s\n' "$2"
    fi
}

# Portable timeout helper (explicitly binds stdin/stdout so backgrounded
# POSIX non-interactive subshells do not redirect stdin to /dev/null)
run_with_timeout() {
    secs="$1"
    in_file="$2"
    out_file="$3"
    shift 3
    "$@" < "$in_file" > "$out_file" 2>&1 &
    cmd_pid=$!
    (
        sleep "$secs"
        kill -TERM "$cmd_pid" 2>/dev/null || true
        sleep 1
        kill -KILL "$cmd_pid" 2>/dev/null || true
    ) >/dev/null 2>&1 &
    watcher_pid=$!
    wait "$cmd_pid"
    rc=$?
    kill "$watcher_pid" 2>/dev/null || true
    wait "$watcher_pid" 2>/dev/null || true
    return "$rc"
}

# Build an isolated mock a-Shell environment in a temp dir
setup_mock_env() {
    case_dir="$TEST_ROOT/$1"
    rm -rf "$case_dir"
    mkdir -p "$case_dir/bin" "$case_dir/home/Documents" "$case_dir/state"
    : > "$case_dir/state/marks.txt"
    : > "$case_dir/state/pick_queue.txt"
    : > "$case_dir/state/pick_cwds.txt"

    cat > "$case_dir/bin/showmarks" <<'EOF_SHOWMARKS'
#!/bin/sh
if [ -f "$MOCK_STATE_DIR/marks.txt" ]; then
    cat "$MOCK_STATE_DIR/marks.txt"
fi
EOF_SHOWMARKS
    chmod +x "$case_dir/bin/showmarks"

    cat > "$case_dir/bin/pickFolder" <<'EOF_PICK'
#!/bin/sh
pwd -P >> "$MOCK_STATE_DIR/pick_cwds.txt"
if [ ! -s "$MOCK_STATE_DIR/pick_queue.txt" ]; then
    exit 0
fi
entry="$(head -n 1 "$MOCK_STATE_DIR/pick_queue.txt")"
tail -n +2 "$MOCK_STATE_DIR/pick_queue.txt" > "$MOCK_STATE_DIR/pick_queue.tmp"
mv "$MOCK_STATE_DIR/pick_queue.tmp" "$MOCK_STATE_DIR/pick_queue.txt"
if [ -n "$entry" ]; then
    if ! grep -Fqx "$entry" "$MOCK_STATE_DIR/marks.txt" 2>/dev/null; then
        printf '%s\n' "$entry" >> "$MOCK_STATE_DIR/marks.txt"
    fi
fi
exit 0
EOF_PICK
    chmod +x "$case_dir/bin/pickFolder"

    printf 'language=pt\n' > "$case_dir/home/Documents/.ipados_file_unlocker.conf"
    printf '%s' "$case_dir"
}

is_locked_file() {
    # Check BSD user immutable flag (uchg) via stat on macOS
    flags="$(stat -f '%Sf' "$1" 2>/dev/null || true)"
    case "$flags" in
        *uchg*) return 0 ;;
        *) return 1 ;;
    esac
}

SHELL_BIN="${TEST_SHELL:-/bin/dash}"
if [ ! -x "$SHELL_BIN" ]; then
    SHELL_BIN="/bin/sh"
fi

printf 'Running tests with shell: %s\n' "$SHELL_BIN"
printf 'Target script: %s\n\n' "$TARGET_SCRIPT"

# --------------------------------------------------------------------
# Test 1: Syntax & safety checks (no delete commands, no dash_iOS traps)
# --------------------------------------------------------------------
if "$SHELL_BIN" -n "$TARGET_SCRIPT" 2>/dev/null; then
    pass "T1a: valid POSIX sh syntax"
else
    fail "T1a: valid POSIX sh syntax"
fi

# Ensure no active rm/rmdir/unlink commands exist in script (comments/strings excluded)
if grep -E '^[[:space:]]*(rm|rmdir|unlink)[[:space:]]' "$TARGET_SCRIPT" >/dev/null 2>&1; then
    fail "T1b: script contains no delete commands"
else
    pass "T1b: script contains no delete commands"
fi

# Ensure dash_iOS deadlock patterns are absent:
# - no heredocs (<<EOF)
# - no sed/grep/head pipes
# - no $(find_...) nested command substitution around functions
trap_hits="$(grep -En '<<[A-Za-z_]|(\|[[:space:]]*(sed|grep|head))|\$\(find_' "$TARGET_SCRIPT" || true)"
if [ -z "$trap_hits" ]; then
    pass "T1c: no dash_iOS deadlock patterns (heredoc / sed-grep pipes / nested function cmdsub)"
else
    fail "T1c: no dash_iOS deadlock patterns (heredoc / sed-grep pipes / nested function cmdsub)" "$trap_hits"
fi

# --------------------------------------------------------------------
# Test 2: First-run cancel [0] and EOF must exit cleanly (no infinite loop)
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t2_cancel)"
rm -f "$env_dir/home/Documents/.ipados_file_unlocker.conf"
out_file="$env_dir/out.txt"
if run_with_timeout 3 /dev/null "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
    "$SHELL_BIN" "$TARGET_SCRIPT"; then
    if grep -Eq 'Desbloquear Lixeira|Unlock Trash|Desbloquear Papelera' "$out_file"; then
        fail "T2a: EOF on language prompt should not enter main menu"
    else
        pass "T2a: EOF on language prompt exits cleanly without hanging"
    fi
else
    fail "T2a: EOF on language prompt timed out or errored"
fi

printf '0\n' > "$env_dir/in.txt"
if run_with_timeout 3 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
    "$SHELL_BIN" "$TARGET_SCRIPT"; then
    if grep -Eq 'Desbloquear Lixeira|Unlock Trash|Desbloquear Papelera' "$out_file"; then
        fail "T2b: cancelling language selection [0] should exit instead of entering menu"
    else
        pass "T2b: cancelling language selection [0] exits cleanly"
    fi
else
    fail "T2b: cancelling language selection [0] timed out or errored"
fi

# --------------------------------------------------------------------
# Test 3: [1] Unlock Trash from ANOTHER folder with iCloud Drive root via pickFolder
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t3_icloud_trash)"
other_dir="$env_dir/other_folder"
icloud_root="$env_dir/Mobile Documents/com~apple~CloudDocs"
mkdir -p "$other_dir" "$icloud_root/.Trash"
printf 'keep-me\n' > "$icloud_root/.Trash/locked_photo.jpg"
chmod 444 "$icloud_root/.Trash/locked_photo.jpg"
chflags uchg "$icloud_root/.Trash/locked_photo.jpg"

printf '~iCloud: %s\n' "$icloud_root" > "$env_dir/state/pick_queue.txt"
# Input: 1 (Unlock Trash), ENTER (open picker), ENTER (pause), 0 (Exit)
printf '1\n\n\n0\n' > "$env_dir/in.txt"

out_file="$env_dir/out.txt"
(
    cd "$other_dir" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && [ -f "$icloud_root/.Trash/locked_photo.jpg" ] && ! is_locked_file "$icloud_root/.Trash/locked_photo.jpg" && [ -w "$icloud_root/.Trash/locked_photo.jpg" ]; then
    pass "T3: [1] Unlock Trash from another folder unlocks iCloud root chosen via pickFolder"
else
    fail "T3: [1] Unlock Trash from another folder unlocks iCloud root chosen via pickFolder" "rc=$rc locked=$(is_locked_file "$icloud_root/.Trash/locked_photo.jpg" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 4: pickFolder is invoked from clean neutral local dir (not stuck in external folder)
# --------------------------------------------------------------------
picked_from="$(head -n 1 "$env_dir/state/pick_cwds.txt" 2>/dev/null || true)"
expected_neutral="$(cd -P "$env_dir/home/Documents" && pwd -P)"
if [ "$picked_from" = "$expected_neutral" ]; then
    pass "T4: pickFolder starts from clean local neutral directory instead of external folder"
else
    fail "T4: pickFolder starts from clean local neutral directory instead of external folder" "got='$picked_from' expected='$expected_neutral'"
fi

# --------------------------------------------------------------------
# Test 5: [1] Unlock Trash from ANOTHER folder unlocks bookmarked
#         File Provider Storage immediately without extra confirmation
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t5_direct_bookmarked_trash)"
other_dir="$env_dir/other_folder"
local_root="$env_dir/File Provider Storage"
mkdir -p "$other_dir" "$local_root/.Trash"
printf 'local-file\n' > "$local_root/.Trash/unlock_directly.txt"
chmod 444 "$local_root/.Trash/unlock_directly.txt"
chflags uchg "$local_root/.Trash/unlock_directly.txt"

printf '~File Provider Storage: %s\n' "$local_root" > "$env_dir/state/marks.txt"

# Input: 1 (Unlock Trash -> unlocks immediately!), ENTER (pause), 0 (Exit)
printf '1\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$other_dir" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && [ -f "$local_root/.Trash/unlock_directly.txt" ] \
    && ! is_locked_file "$local_root/.Trash/unlock_directly.txt" \
    && [ -w "$local_root/.Trash/unlock_directly.txt" ] \
    && [ ! -s "$env_dir/state/pick_cwds.txt" ]; then
    pass "T5: [1] unlocks bookmarked File Provider Storage Trash immediately without extra prompt"
else
    fail "T5: [1] unlocks bookmarked File Provider Storage Trash immediately without extra prompt" "rc=$rc locked=$(is_locked_file "$local_root/.Trash/unlock_directly.txt" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 6: [1] Unlock Trash from inside a SUBFOLDER of an authorized root
#         (no showmarks needed — walks up to accessible ancestor .Trash)
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t6_subfolder_ancestor)"
fp_root="$env_dir/File Provider Storage"
sub_dir="$fp_root/Camera/2026"
mkdir -p "$fp_root/.Trash" "$sub_dir"
printf 'raw-photo\n' > "$fp_root/.Trash/IMG_0001.ARW"
chmod 444 "$fp_root/.Trash/IMG_0001.ARW"
chflags uchg "$fp_root/.Trash/IMG_0001.ARW"

# Input: 1 (Unlock Trash -> unlocks directly), ENTER (pause), 0 (Exit)
printf '1\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$sub_dir" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && ! is_locked_file "$fp_root/.Trash/IMG_0001.ARW" && [ -w "$fp_root/.Trash/IMG_0001.ARW" ]; then
    pass "T6: [1] detects ancestor .Trash when started inside a subfolder"
else
    fail "T6: [1] detects ancestor .Trash when started inside a subfolder" "rc=$rc locked=$(is_locked_file "$fp_root/.Trash/IMG_0001.ARW" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 7: [1] Retry loop when user first picks a folder without .Trash,
#         then picks the real root on retry
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t7_retry_picker)"
wrong_dir="$env_dir/NoTrashHere"
good_root="$env_dir/GoodRoot"
mkdir -p "$wrong_dir" "$good_root/.Trash"
printf 'video\n' > "$good_root/.Trash/clip.mov"
chflags uchg "$good_root/.Trash/clip.mov"

{
    printf '~NoTrashHere: %s\n' "$wrong_dir"
    printf '~GoodRoot: %s\n' "$good_root"
} > "$env_dir/state/pick_queue.txt"

# Input: 1 (Unlock Trash), ENTER (open picker -> wrong_dir), 1 (Retry picker), ENTER (open picker -> good_root), ENTER (pause), 0 (Exit)
printf '1\n\n1\n\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && ! is_locked_file "$good_root/.Trash/clip.mov"; then
    pass "T7: [1] allows retrying picker when chosen folder has no .Trash"
else
    fail "T7: [1] allows retrying picker when chosen folder has no .Trash" "rc=$rc locked=$(is_locked_file "$good_root/.Trash/clip.mov" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 8: [1] Directly picking a .Trash folder works (does not look for .Trash/.Trash)
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t8_direct_trash)"
direct_trash="$env_dir/External/.Trash"
mkdir -p "$direct_trash"
printf 'item\n' > "$direct_trash/stuck.pdf"
chflags uchg "$direct_trash/stuck.pdf"

printf '~TrashDirect: %s\n' "$direct_trash" > "$env_dir/state/pick_queue.txt"
printf '1\n\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && ! is_locked_file "$direct_trash/stuck.pdf"; then
    pass "T8: [1] accepts .Trash selected directly in pickFolder"
else
    fail "T8: [1] accepts .Trash selected directly in pickFolder" "rc=$rc locked=$(is_locked_file "$direct_trash/stuck.pdf" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 9: [2] Custom folder unlocks nested chmod-000 + uchg directory & preserves files
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t9_nested_locked)"
custom_dir="$env_dir/CameraCard"
mkdir -p "$custom_dir/locked_sub"
printf 'top-secret\n' > "$custom_dir/top.jpg"
printf 'deep-secret\n' > "$custom_dir/locked_sub/deep.jpg"
chmod 444 "$custom_dir/top.jpg" "$custom_dir/locked_sub/deep.jpg"
chflags uchg "$custom_dir/top.jpg" "$custom_dir/locked_sub/deep.jpg"
chmod 000 "$custom_dir/locked_sub"

printf '~CameraCard: %s\n' "$custom_dir" > "$env_dir/state/pick_queue.txt"
# Input: 2 (Select folder), ENTER (open picker), s (Confirm), ENTER (pause), 0 (Exit)
printf '2\n\ns\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && [ -f "$custom_dir/top.jpg" ] && ! is_locked_file "$custom_dir/top.jpg" && [ -w "$custom_dir/top.jpg" ] \
    && [ -f "$custom_dir/locked_sub/deep.jpg" ] && ! is_locked_file "$custom_dir/locked_sub/deep.jpg" && [ -w "$custom_dir/locked_sub/deep.jpg" ]; then
    pass "T9: [2] unlocks nested chmod-000 + uchg files and deletes nothing"
else
    fail "T9: [2] unlocks nested chmod-000 + uchg files and deletes nothing" "rc=$rc"
fi

# --------------------------------------------------------------------
# Test 10: English mode works cleanly end-to-end
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t10_english)"
printf 'language=en\n' > "$env_dir/home/Documents/.ipados_file_unlocker.conf"
fp_root="$env_dir/File Provider Storage"
mkdir -p "$fp_root/.Trash"
printf 'en-file\n' > "$fp_root/.Trash/doc.txt"
chflags uchg "$fp_root/.Trash/doc.txt"
printf '~File Provider Storage: %s\n' "$fp_root" > "$env_dir/state/marks.txt"

printf '1\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && ! is_locked_file "$fp_root/.Trash/doc.txt" && grep -q 'Unlock completed' "$out_file"; then
    pass "T10: English UI unlocks bookmarked Trash cleanly"
else
    fail "T10: English UI unlocks bookmarked Trash cleanly" "rc=$rc"
fi

# --------------------------------------------------------------------
# Test 11: In-process pickFolder (chdir into ALREADY-bookmarked folder,
#          starting from inside that same external folder!)
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t11_inprocess_already_bookmarked)"
already_dir="$env_dir/File Provider Storage/Camera Raw"
mkdir -p "$already_dir"
printf 'already-bookmarked\n' > "$already_dir/photo.dng"
chmod 444 "$already_dir/photo.dng"
chflags uchg "$already_dir/photo.dng"
printf '~Camera Raw: %s\n' "$already_dir" > "$env_dir/state/marks.txt"

# Build a wrapper that defines pickFolder as an in-process function (simulating
# a-Shell's real cd_main/chdir behavior) and sources the script under test.
cat > "$env_dir/inprocess_runner.sh" <<EOF_RUNNER
#!/bin/sh
pickFolder() {
    pwd -P >> "$env_dir/state/pick_cwds.txt"
    cd -P "$already_dir"
}
. "$TARGET_SCRIPT"
EOF_RUNNER
chmod +x "$env_dir/inprocess_runner.sh"

# Start inside $already_dir, pick [2], ENTER (picker re-picks $already_dir), s (confirm), ENTER, 0 (exit)
printf '2\n\ns\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$already_dir" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$env_dir/inprocess_runner.sh"
)
rc=$?

picked_from_11="$(head -n 1 "$env_dir/state/pick_cwds.txt" 2>/dev/null || true)"
expected_neutral_11="$(cd -P "$env_dir/home/Documents" && pwd -P)"
if [ "$rc" -eq 0 ] \
    && [ "$picked_from_11" = "$expected_neutral_11" ] \
    && [ -f "$already_dir/photo.dng" ] \
    && ! is_locked_file "$already_dir/photo.dng" \
    && [ -w "$already_dir/photo.dng" ]; then
    pass "T11: in-process pickFolder re-selecting an already-bookmarked folder works cleanly"
else
    fail "T11: in-process pickFolder re-selecting an already-bookmarked folder works cleanly" "rc=$rc picked_from='$picked_from_11' locked=$(is_locked_file "$already_dir/photo.dng" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 12: Spaces, accents, parentheses, and quotes in folder/file names
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t12_special_chars)"
tricky_root="$env_dir/Cartão SD (Câmera) 'Backup'"
mkdir -p "$tricky_root/.Trash/Pasta Com Espaços (2026)"
tricky_file="$tricky_root/.Trash/Pasta Com Espaços (2026)/Foto Ação #1.JPG"
printf 'special-content\n' > "$tricky_file"
chmod 444 "$tricky_file"
chflags uchg "$tricky_file"

printf '~SD Backup: %s\n' "$tricky_root" > "$env_dir/state/pick_queue.txt"
printf '1\n\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] && [ -f "$tricky_file" ] && ! is_locked_file "$tricky_file" && [ -w "$tricky_file" ]; then
    pass "T12: handles spaces, accents, parentheses, and quotes in paths"
else
    fail "T12: handles spaces, accents, parentheses, and quotes in paths" "rc=$rc locked=$(is_locked_file "$tricky_file" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 13: First-run Spanish [3] selection persists language=es & shows ES menu
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t13_spanish_first_run)"
rm -f "$env_dir/home/Documents/.ipados_file_unlocker.conf"
# Input: 3 (Español), 0 (Salir)
printf '3\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?
saved_lang="$(cat "$env_dir/home/Documents/.ipados_file_unlocker.conf" 2>/dev/null || true)"

if [ "$rc" -eq 0 ] \
    && [ "$saved_lang" = "language=es" ] \
    && grep -Fq '[3] Español (ES)' "$out_file" \
    && grep -Fq '[1] Desbloquear Papelera' "$out_file" \
    && grep -Fq '[2] Seleccionar carpeta para desbloquear' "$out_file" \
    && grep -Fq '[3] Cambiar idioma' "$out_file" \
    && grep -Fq 'Saliendo.' "$out_file"; then
    pass "T13: first-run [3] selects Español (ES), saves language=es, and renders Spanish menu"
else
    fail "T13: first-run [3] selects Español (ES), saves language=es, and renders Spanish menu" "rc=$rc saved='$saved_lang'"
fi

# --------------------------------------------------------------------
# Test 14: Persisted language=es skips language prompt & unlocks Trash directly
# --------------------------------------------------------------------
fp_root="$env_dir/File Provider Storage"
mkdir -p "$fp_root/.Trash"
printf 'es-trash-file\n' > "$fp_root/.Trash/documento.pdf"
chmod 444 "$fp_root/.Trash/documento.pdf"
chflags uchg "$fp_root/.Trash/documento.pdf"
printf '~File Provider Storage: %s\n' "$fp_root" > "$env_dir/state/marks.txt"

# Re-run using persisted language=es from T13: 1 (Desbloquear Papelera), ENTER (pause), 0 (Salir)
printf '1\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out_t14.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && ! grep -Fq 'Selecciona el idioma:' "$out_file" \
    && [ -f "$fp_root/.Trash/documento.pdf" ] \
    && ! is_locked_file "$fp_root/.Trash/documento.pdf" \
    && [ -w "$fp_root/.Trash/documento.pdf" ] \
    && [ ! -s "$env_dir/state/pick_cwds.txt" ] \
    && grep -Fq 'Desbloqueo completado.' "$out_file" \
    && grep -Fq 'No se eliminó ningún archivo.' "$out_file"; then
    pass "T14: persisted language=es skips language prompt and [1] unlocks bookmarked Trash directly"
else
    fail "T14: persisted language=es skips language prompt and [1] unlocks bookmarked Trash directly" "rc=$rc locked=$(is_locked_file "$fp_root/.Trash/documento.pdf" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 15: Spanish [2] custom folder confirmation accepts 's'
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t15_spanish_confirm_s)"
printf 'language=es\n' > "$env_dir/home/Documents/.ipados_file_unlocker.conf"
es_dir="$env_dir/Fotos Viaje"
mkdir -p "$es_dir"
printf 'es-photo-s\n' > "$es_dir/playa.jpg"
chmod 444 "$es_dir/playa.jpg"
chflags uchg "$es_dir/playa.jpg"
printf '~Fotos Viaje: %s\n' "$es_dir" > "$env_dir/state/pick_queue.txt"

# Input: 2 (Seleccionar carpeta), ENTER (abrir selector), s (confirmar), ENTER (pausa), 0 (Salir)
printf '2\n\ns\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && [ -f "$es_dir/playa.jpg" ] \
    && ! is_locked_file "$es_dir/playa.jpg" \
    && [ -w "$es_dir/playa.jpg" ] \
    && grep -Fq '¿Deseas desbloquear esta carpeta y todo su contenido?' "$out_file" \
    && grep -Fq 'Desbloqueo completado.' "$out_file"; then
    pass "T15: Spanish [2] custom folder confirmation with 's' unlocks files cleanly"
else
    fail "T15: Spanish [2] custom folder confirmation with 's' unlocks files cleanly" "rc=$rc locked=$(is_locked_file "$es_dir/playa.jpg" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 16: Spanish [2] custom folder confirmation accepts accented 'sí' and 'SÍ'
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t16_spanish_confirm_si)"
printf 'language=es\n' > "$env_dir/home/Documents/.ipados_file_unlocker.conf"
es_dir_1="$env_dir/Carpeta Uno"
es_dir_2="$env_dir/Carpeta Dos"
mkdir -p "$es_dir_1" "$es_dir_2"
printf 'es-photo-si\n' > "$es_dir_1/foto1.dng"
printf 'es-photo-SI\n' > "$es_dir_2/foto2.dng"
chmod 444 "$es_dir_1/foto1.dng" "$es_dir_2/foto2.dng"
chflags uchg "$es_dir_1/foto1.dng" "$es_dir_2/foto2.dng"
{
    printf '~Carpeta Uno: %s\n' "$es_dir_1"
    printf '~Carpeta Dos: %s\n' "$es_dir_2"
} > "$env_dir/state/pick_queue.txt"

# Input: 2 -> ENTER -> sí -> ENTER -> 2 -> ENTER -> SÍ -> ENTER -> 0
printf '2\n\nsí\n\n2\n\nSÍ\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && [ -f "$es_dir_1/foto1.dng" ] && ! is_locked_file "$es_dir_1/foto1.dng" && [ -w "$es_dir_1/foto1.dng" ] \
    && [ -f "$es_dir_2/foto2.dng" ] && ! is_locked_file "$es_dir_2/foto2.dng" && [ -w "$es_dir_2/foto2.dng" ]; then
    pass "T16: Spanish [2] custom folder confirmation accepts accented 'sí' and 'SÍ'"
else
    fail "T16: Spanish [2] custom folder confirmation accepts accented 'sí' and 'SÍ'" "rc=$rc"
fi

# --------------------------------------------------------------------
# Test 17: Spanish [2] cancellation with 'n' leaves locked files untouched
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t17_spanish_cancel)"
printf 'language=es\n' > "$env_dir/home/Documents/.ipados_file_unlocker.conf"
es_cancel_dir="$env_dir/No Tocar"
mkdir -p "$es_cancel_dir"
printf 'keep-locked\n' > "$es_cancel_dir/archivo.txt"
chmod 444 "$es_cancel_dir/archivo.txt"
chflags uchg "$es_cancel_dir/archivo.txt"
printf '~No Tocar: %s\n' "$es_cancel_dir" > "$env_dir/state/pick_queue.txt"

printf '2\n\nn\n\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?

if [ "$rc" -eq 0 ] \
    && is_locked_file "$es_cancel_dir/archivo.txt" \
    && grep -Fq 'Operación cancelada. No se realizó ningún cambio.' "$out_file"; then
    pass "T17: Spanish [2] cancellation with 'n' leaves files locked"
else
    fail "T17: Spanish [2] cancellation with 'n' leaves files locked" "rc=$rc locked=$(is_locked_file "$es_cancel_dir/archivo.txt" && echo yes || echo no)"
fi

# --------------------------------------------------------------------
# Test 18: Menu [3] switches saved preference from PT-BR to Español (ES)
# --------------------------------------------------------------------
env_dir="$(setup_mock_env t18_switch_pt_to_es)"
# Starts as language=pt (default from setup_mock_env); input: 3 (Alterar idioma), 3 (Español), 0 (Salir)
printf '3\n3\n0\n' > "$env_dir/in.txt"
out_file="$env_dir/out.txt"
(
    cd "$env_dir/home/Documents" || exit 1
    run_with_timeout 5 "$env_dir/in.txt" "$out_file" env HOME="$env_dir/home" PATH="$env_dir/bin:/usr/bin:/bin" MOCK_STATE_DIR="$env_dir/state" \
        "$SHELL_BIN" "$TARGET_SCRIPT"
)
rc=$?
saved_lang="$(cat "$env_dir/home/Documents/.ipados_file_unlocker.conf" 2>/dev/null || true)"

if [ "$rc" -eq 0 ] \
    && [ "$saved_lang" = "language=es" ] \
    && grep -Fq '[1] Desbloquear Lixeira' "$out_file" \
    && grep -Fq '[1] Desbloquear Papelera' "$out_file" \
    && grep -Fq 'Saliendo.' "$out_file"; then
    pass "T18: menu [3] switches language from PT-BR to ES and persists language=es"
else
    fail "T18: menu [3] switches language from PT-BR to ES and persists language=es" "rc=$rc saved='$saved_lang'"
fi

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
[ "$FAIL_COUNT" -eq 0 ]
