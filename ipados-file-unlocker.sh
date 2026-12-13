#!/bin/sh
#
# iOS/iPadOS File Unlocker
# Version 1.1.0
#
# SAFETY / SEGURANÇA / SEGURIDAD
# This script NEVER deletes files or folders.
# Este script NUNCA apaga arquivos ou pastas.
# Este script NUNCA elimina archivos ni carpetas.
#
# It only runs:
#   chflags -R -- nouchg
#   chmod   -R -- u+rwX
#
# Designed for a-Shell on iPhone and iPad.
# Written in pure POSIX sh without nested subshells, heredocs, or
# external text pipes (sed/grep/head) to avoid dash_iOS pipe deadlocks.
#

VERSION="1.1.0"
UI_LANG=""
NL='
'

# a-Shell can write to Documents/Library/tmp, but not always to the
# application container root. Keep the preference file in Documents
# and use it as the clean local neutral directory before pickFolder.
if [ -d "$HOME/Documents" ] && [ -w "$HOME/Documents" ]; then
    CONFIG_DIR="$HOME/Documents"
elif [ -d "$HOME" ] && [ -w "$HOME" ]; then
    CONFIG_DIR="$HOME"
else
    CONFIG_DIR="${PWD:-$(pwd)}"
fi

CONFIG_FILE="$CONFIG_DIR/.ipados_file_unlocker.conf"
PICK_NEUTRAL_DIR="$CONFIG_DIR"

NORMALIZED_PATH=""
REAL_PWD=""
START_DIR=""
BOOKMARK_PATH=""
SELECTED_FOLDER=""
FOUND_TRASH=""

normalize_path() {
    p="$1"
    while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do
        p="${p%/}"
    done
    NORMALIZED_PATH="$p"
}

# In a-Shell's dash_iOS, the pwd builtin caches curdir/physdir even after
# pickFolder changes the process working directory via cd_main/chdir.
# Running "cd -P ." forces dash_iOS docd()/setpwd(NULL, 1) to call getcwd()
# and refresh $PWD without leaving the current directory.
sync_pwd() {
    cd -P . >/dev/null 2>&1 || true
    REAL_PWD="${PWD:-}"
    if [ -z "$REAL_PWD" ]; then
        REAL_PWD="$(pwd -P 2>/dev/null || pwd)"
    fi
    normalize_path "$REAL_PWD"
    REAL_PWD="$NORMALIZED_PATH"
}

restore_dir() {
    target_dir="$1"
    if [ -n "$target_dir" ] && [ -d "$target_dir" ]; then
        cd -P "$target_dir" >/dev/null 2>&1 || true
        sync_pwd
    fi
}

is_safe_target() {
    normalize_path "$1"
    check="$NORMALIZED_PATH"

    case "$check" in
        ""|"/"|"/System"|"/System/"*|"/usr"|"/usr/"*|"/bin"|"/bin/"*|"/sbin"|"/sbin/"*|"/etc"|"/etc/"*|"/var"|"/private"|"/private/var"|"/Library"|"/Applications")
            return 1
            ;;
        /*)
            [ -d "$check" ]
            return $?
            ;;
        *)
            return 1
            ;;
    esac
}

is_ancestor_stop_dir() {
    case "$1" in
        ""|"/"|"/var"|"/private"|"/private/var"|"/private/var/mobile"|"/var/mobile"|"/private/var/mobile/Containers"|"/private/var/mobile/Containers/Shared"|"/private/var/mobile/Containers/Shared/AppGroup"|"/private/var/mobile/Library"|"/private/var/mobile/Library/Mobile Documents"|"/private/var/mobile/Library/LiveFiles"|"/Users"|"/home"|"/tmp"|"/private/tmp"|"$HOME"|"/private$HOME"|"$CONFIG_DIR"|"/private$CONFIG_DIR")
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

save_language() {
    printf 'language=%s\n' "$UI_LANG" > "$CONFIG_FILE" 2>/dev/null
}

load_language() {
    if [ ! -f "$CONFIG_FILE" ]; then
        return 1
    fi

    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            language=pt)
                UI_LANG="pt"
                return 0
                ;;
            language=en)
                UI_LANG="en"
                return 0
                ;;
            language=es)
                UI_LANG="es"
                return 0
                ;;
        esac
    done < "$CONFIG_FILE"

    return 1
}

choose_language() {
    while :; do
        printf '\n'
        printf '========================================\n'
        printf '      iOS/iPadOS File Unlocker\n'
        printf '========================================\n\n'
        printf 'Selecione o idioma / Select language / Selecciona el idioma:\n\n'
        printf '  [1] Português (PT-BR)\n'
        printf '  [2] English (EN)\n'
        printf '  [3] Español (ES)\n'
        printf '  [0] Cancelar / Cancel\n\n'
        printf '> '
        IFS= read -r choice || return 1

        case "$choice" in
            1)
                UI_LANG="pt"
                if ! save_language; then
                    printf '\nAviso: não foi possível salvar o idioma.\n'
                fi
                return 0
                ;;
            2)
                UI_LANG="en"
                if ! save_language; then
                    printf '\nWarning: language preference could not be saved.\n'
                fi
                return 0
                ;;
            3)
                UI_LANG="es"
                if ! save_language; then
                    printf '\nAviso: no se pudo guardar la preferencia de idioma.\n'
                fi
                return 0
                ;;
            0)
                return 1
                ;;
            *)
                printf '\nOpção inválida / Invalid option / Opción no válida.\n'
                ;;
        esac
    done
}

pause_screen() {
    printf '\n'
    case "$UI_LANG" in
        pt)
            printf 'Pressione ENTER para continuar...'
            ;;
        es)
            printf 'Presiona ENTER para continuar...'
            ;;
        *)
            printf 'Press ENTER to continue...'
            ;;
    esac
    IFS= read -r _ || true
}

check_commands() {
    missing=""

    for cmd in chflags chmod; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing="$missing $cmd"
        fi
    done

    if [ -n "$missing" ]; then
        printf '\n'
        case "$UI_LANG" in
            pt)
                printf 'Erro: comandos indisponíveis:%s\n' "$missing"
                printf 'Atualize o a-Shell e tente novamente.\n'
                ;;
            es)
                printf 'Error: comandos no disponibles:%s\n' "$missing"
                printf 'Actualiza a-Shell e inténtalo de nuevo.\n'
                ;;
            *)
                printf 'Error: unavailable commands:%s\n' "$missing"
                printf 'Update a-Shell and try again.\n'
                ;;
        esac
        exit 1
    fi
}

unlock_target() {
    if ! is_safe_target "$1"; then
        case "$UI_LANG" in
            pt)
                printf '\nOperação cancelada: pasta inválida ou insegura.\n'
                ;;
            es)
                printf '\nOperación cancelada: carpeta no válida o insegura.\n'
                ;;
            *)
                printf '\nOperation canceled: invalid or unsafe folder.\n'
                ;;
        esac
        return 1
    fi

    target="$NORMALIZED_PATH"

    case "$UI_LANG" in
        pt)
            printf '\nRemovendo flags de bloqueio...\n'
            printf 'Restaurando permissões de leitura/escrita...\n\n'
            ;;
        es)
            printf '\nQuitando atributos de bloqueo...\n'
            printf 'Restaurando permisos de lectura y escritura...\n\n'
            ;;
        *)
            printf '\nRemoving file-lock flags...\n'
            printf 'Restoring read/write permissions...\n\n'
            ;;
    esac

    chflags -R -- nouchg "$target"
    flags_status=$?

    chmod -R -- u+rwX "$target"
    perms_status=$?

    # If a subdirectory lacked search/write bits on the first pass, chmod
    # unlocked directory traversal; run one follow-up pass for nested items.
    if [ "$flags_status" -ne 0 ] || [ "$perms_status" -ne 0 ]; then
        chflags -R -- nouchg "$target"
        flags_status=$?

        chmod -R -- u+rwX "$target"
        perms_status=$?
    fi

    printf '\n'

    if [ "$flags_status" -eq 0 ] && [ "$perms_status" -eq 0 ]; then
        case "$UI_LANG" in
            pt)
                printf '✓ Desbloqueio concluído.\n\n'
                printf 'Nenhum arquivo foi apagado.\n'
                printf 'Volte ao app Arquivos e tente apagar, mover\n'
                printf 'ou restaurar os itens normalmente.\n'
                ;;
            es)
                printf '✓ Desbloqueo completado.\n\n'
                printf 'No se eliminó ningún archivo.\n'
                printf 'Vuelve a la app Archivos e intenta eliminar, mover\n'
                printf 'o restaurar los elementos normalmente.\n'
                ;;
            *)
                printf '✓ Unlock completed.\n\n'
                printf 'No files were deleted.\n'
                printf 'Return to the Files app and try to delete, move,\n'
                printf 'or restore the items normally.\n'
                ;;
        esac
        return 0
    fi

    case "$UI_LANG" in
        pt)
            printf '⚠ O processo terminou com avisos.\n'
            printf 'Alguns itens podem continuar bloqueados.\n'
            printf 'Nenhum arquivo foi apagado.\n'
            ;;
        es)
            printf '⚠ El proceso finalizó con advertencias.\n'
            printf 'Algunos elementos pueden seguir bloqueados.\n'
            printf 'No se eliminó ningún archivo.\n'
            ;;
        *)
            printf '⚠ The process finished with warnings.\n'
            printf 'Some items may still be locked.\n'
            printf 'No files were deleted.\n'
            ;;
    esac

    return 1
}

extract_bookmark_path() {
    bm_line="$1"
    BOOKMARK_PATH=""

    case "$bm_line" in
        *": "*)
            normalize_path "${bm_line#*: }"
            BOOKMARK_PATH="$NORMALIZED_PATH"
            [ -n "$BOOKMARK_PATH" ]
            return $?
            ;;
    esac

    return 1
}

marks_contains_line() {
    case "${NL}${1}${NL}" in
        *"${NL}${2}${NL}"*) return 0 ;;
        *) return 1 ;;
    esac
}

resolve_trash_from_path() {
    FOUND_TRASH=""
    normalize_path "$1"
    probe="$NORMALIZED_PATH"

    if [ -z "$probe" ] || [ ! -d "$probe" ]; then
        return 1
    fi

    # Accept .Trash / .Trashes directly if the user selected it
    case "$probe" in
        */.Trash|*/.Trashes)
            FOUND_TRASH="$probe"
            return 0
            ;;
    esac

    if [ -d "$probe/.Trash" ]; then
        FOUND_TRASH="$probe/.Trash"
        return 0
    fi

    if [ -d "$probe/.Trashes" ]; then
        FOUND_TRASH="$probe/.Trashes"
        return 0
    fi

    # If the user is inside an authorized subfolder (e.g. On My iPad/Camera),
    # walk up accessible parent directories to find the provider root's .Trash.
    while ! is_ancestor_stop_dir "$probe"; do
        parent="${probe%/*}"
        if [ -z "$parent" ] || [ "$parent" = "$probe" ] || is_ancestor_stop_dir "$parent"; then
            break
        fi

        if [ -d "$parent/.Trash" ]; then
            FOUND_TRASH="$parent/.Trash"
            return 0
        fi

        if [ -d "$parent/.Trashes" ]; then
            FOUND_TRASH="$parent/.Trashes"
            return 0
        fi

        probe="$parent"
    done

    return 1
}

find_authorized_trash() {
    FOUND_TRASH=""
    sync_pwd

    # Fast path: current folder or an accessible ancestor already has .Trash
    if resolve_trash_from_path "$REAL_PWD"; then
        return 0
    fi

    if ! command -v showmarks >/dev/null 2>&1; then
        return 1
    fi

    marks="$(showmarks 2>/dev/null)"
    if [ -z "$marks" ]; then
        return 1
    fi

    # Pass 1: prefer the primary local Files root ("File Provider Storage")
    rest="$marks"
    while [ -n "$rest" ]; do
        case "$rest" in
            *"$NL"*)
                line="${rest%%"$NL"*}"
                rest="${rest#*"$NL"}"
                ;;
            *)
                line="$rest"
                rest=""
                ;;
        esac

        case "$line" in
            *"File Provider Storage"*)
                if extract_bookmark_path "$line"; then
                    if [ -d "$BOOKMARK_PATH/.Trash" ]; then
                        FOUND_TRASH="$BOOKMARK_PATH/.Trash"
                        return 0
                    fi
                fi
                ;;
        esac
    done

    # Pass 2: check any other authorized root (e.g. iCloud Drive, external drive)
    rest="$marks"
    while [ -n "$rest" ]; do
        case "$rest" in
            *"$NL"*)
                line="${rest%%"$NL"*}"
                rest="${rest#*"$NL"}"
                ;;
            *)
                line="$rest"
                rest=""
                ;;
        esac

        case "$line" in
            ""|"~:"*|"~home:"*|"~shortcuts:"*|"~group:"*)
                continue
                ;;
        esac

        if extract_bookmark_path "$line"; then
            case "$BOOKMARK_PATH" in
                "$HOME"|"/private$HOME"|"$CONFIG_DIR"|"/private$CONFIG_DIR")
                    continue
                    ;;
            esac
            if [ -d "$BOOKMARK_PATH/.Trash" ]; then
                FOUND_TRASH="$BOOKMARK_PATH/.Trash"
                return 0
            fi
            if [ -d "$BOOKMARK_PATH/.Trashes" ]; then
                FOUND_TRASH="$BOOKMARK_PATH/.Trashes"
                return 0
            fi
        fi
    done

    return 1
}

select_folder_safely() {
    SELECTED_FOLDER=""

    if ! command -v pickFolder >/dev/null 2>&1; then
        return 1
    fi

    sync_pwd
    orig_dir="$REAL_PWD"

    # Switch to a-Shell's clean local Documents directory before invoking
    # pickFolder so UIDocumentPickerViewController does not open trapped
    # inside an external File Provider folder (which can freeze on iPadOS 26+)
    # and so re-picking the previous external folder still changes $PWD.
    if [ -d "$PICK_NEUTRAL_DIR" ]; then
        cd -P "$PICK_NEUTRAL_DIR" >/dev/null 2>&1 || true
    fi

    sync_pwd
    before_pwd="$REAL_PWD"

    if command -v showmarks >/dev/null 2>&1; then
        before_marks="$(showmarks 2>/dev/null)"
    else
        before_marks=""
    fi

    pickFolder

    sync_pwd
    after_pwd="$REAL_PWD"

    if [ -n "$after_pwd" ] && [ "$after_pwd" != "$before_pwd" ] && [ -d "$after_pwd" ]; then
        SELECTED_FOLDER="$after_pwd"
        return 0
    fi

    # Fallback for a-Shell builds where pickFolder bookmarks the selected
    # directory without updating the script process's working directory.
    if command -v showmarks >/dev/null 2>&1; then
        after_marks="$(showmarks 2>/dev/null)"
        rest="$after_marks"

        while [ -n "$rest" ]; do
            case "$rest" in
                *"$NL"*)
                    line="${rest%%"$NL"*}"
                    rest="${rest#*"$NL"}"
                    ;;
                *)
                    line="$rest"
                    rest=""
                    ;;
            esac

            [ -z "$line" ] && continue

            if ! marks_contains_line "$before_marks" "$line"; then
                if extract_bookmark_path "$line" && [ -d "$BOOKMARK_PATH" ]; then
                    SELECTED_FOLDER="$BOOKMARK_PATH"
                    return 0
                fi
            fi
        done
    fi

    restore_dir "$orig_dir"
    return 1
}

pick_trash_with_selector() {
    while :; do
        printf '\n'
        case "$UI_LANG" in
            pt)
                printf 'No seletor, escolha a raiz onde está a Lixeira\n'
                printf '(ex.: "No Meu iPhone / No Meu iPad" ou "iCloud Drive").\n'
                printf 'Nenhum arquivo será apagado.\n\n'
                printf 'Pressione ENTER para abrir o seletor...'
                ;;
            es)
                printf 'En el selector, elige la raíz donde está la Papelera\n'
                printf '(p. ej., "En mi iPhone / En mi iPad" o "iCloud Drive").\n'
                printf 'No se eliminará ningún archivo.\n\n'
                printf 'Presiona ENTER para abrir el selector...'
                ;;
            *)
                printf 'In the picker, choose the root containing Trash\n'
                printf '(e.g., "On My iPhone / On My iPad" or "iCloud Drive").\n'
                printf 'No files will be deleted.\n\n'
                printf 'Press ENTER to open the picker...'
                ;;
        esac

        IFS= read -r _ || return 1

        if ! select_folder_safely; then
            printf '\n'
            case "$UI_LANG" in
                pt)
                    printf '✗ Nenhuma pasta foi selecionada ou identificada.\n'
                    printf 'Nada foi alterado.\n\n'
                    printf '  [1] Tentar novamente (abrir seletor)\n'
                    printf '  [0] Voltar ao menu\n\n'
                    printf '> '
                    ;;
                es)
                    printf '✗ No se seleccionó ni identificó ninguna carpeta.\n'
                    printf 'No se realizó ningún cambio.\n\n'
                    printf '  [1] Intentar de nuevo (abrir selector)\n'
                    printf '  [0] Volver al menú\n\n'
                    printf '> '
                    ;;
                *)
                    printf '✗ No folder was selected or identified.\n'
                    printf 'Nothing was changed.\n\n'
                    printf '  [1] Try again (open picker)\n'
                    printf '  [0] Back to menu\n\n'
                    printf '> '
                    ;;
            esac

            IFS= read -r retry || return 1
            case "$retry" in
                1|s|S|sim|Sim|SIM|sí|Sí|si|Si|SI|SÍ|y|Y|yes|Yes|YES)
                    continue
                    ;;
                *)
                    return 1
                    ;;
            esac
        fi

        picked="$SELECTED_FOLDER"

        if resolve_trash_from_path "$picked"; then
            case "$UI_LANG" in
                pt)
                    printf '\nLixeira encontrada:\n%s\n' "$FOUND_TRASH"
                    ;;
                es)
                    printf '\nPapelera encontrada:\n%s\n' "$FOUND_TRASH"
                    ;;
                *)
                    printf '\nTrash folder found:\n%s\n' "$FOUND_TRASH"
                    ;;
            esac

            unlock_target "$FOUND_TRASH"
            return $?
        fi

        printf '\n'
        case "$UI_LANG" in
            pt)
                printf '✗ Nenhuma pasta .Trash foi encontrada em:\n%s\n\n' "$picked"
                printf 'Verifique se você escolheu a raiz (ex.: "No Meu iPhone / No Meu iPad"\n'
                printf 'ou "iCloud Drive") e não uma subpasta, ou se há itens em Apagados.\n'
                printf 'Nada foi alterado.\n\n'
                printf '  [1] Tentar novamente (abrir seletor)\n'
                printf '  [0] Voltar ao menu\n\n'
                printf '> '
                ;;
            es)
                printf '✗ No se encontró ninguna carpeta .Trash en:\n%s\n\n' "$picked"
                printf 'Asegúrate de haber elegido la raíz (p. ej., "En mi iPhone / En mi iPad"\n'
                printf 'o "iCloud Drive") y no una subcarpeta, y de que haya elementos en\n'
                printf 'Eliminados. No se realizó ningún cambio.\n\n'
                printf '  [1] Intentar de nuevo (abrir selector)\n'
                printf '  [0] Volver al menú\n\n'
                printf '> '
                ;;
            *)
                printf '✗ No .Trash folder was found inside:\n%s\n\n' "$picked"
                printf 'Make sure you selected the root (e.g., "On My iPhone / On My iPad"\n'
                printf 'or "iCloud Drive") rather than a subfolder, and that Recently Deleted\n'
                printf 'contains items. Nothing was changed.\n\n'
                printf '  [1] Try again (open picker)\n'
                printf '  [0] Back to menu\n\n'
                printf '> '
                ;;
        esac

        IFS= read -r retry || return 1
        case "$retry" in
            1|s|S|sim|Sim|SIM|sí|Sí|si|Si|SI|SÍ|y|Y|yes|Yes|YES)
                continue
                ;;
            *)
                return 1
                ;;
        esac
    done
}

unlock_trash() {
    printf '\n'

    case "$UI_LANG" in
        pt)
            printf '=== Desbloquear Lixeira ===\n\n'
            printf 'Verificando raízes já autorizadas no a-Shell...\n'
            ;;
        es)
            printf '=== Desbloquear Papelera ===\n\n'
            printf 'Comprobando raíces ya autorizadas en a-Shell...\n'
            ;;
        *)
            printf '=== Unlock Trash ===\n\n'
            printf 'Checking already-authorized roots in a-Shell...\n'
            ;;
    esac

    if find_authorized_trash; then
        detected_trash="$FOUND_TRASH"

        case "$UI_LANG" in
            pt)
                printf '\nLixeira encontrada:\n%s\n' "$detected_trash"
                ;;
            es)
                printf '\nPapelera encontrada:\n%s\n' "$detected_trash"
                ;;
            *)
                printf '\nTrash folder found:\n%s\n' "$detected_trash"
                ;;
        esac

        unlock_target "$detected_trash"
        return $?
    fi

    case "$UI_LANG" in
        pt)
            printf '\nNenhuma Lixeira acessível foi localizada automaticamente.\n'
            ;;
        es)
            printf '\nNo se encontró automáticamente ninguna Papelera accesible.\n'
            ;;
        *)
            printf '\nNo accessible Trash folder was found automatically.\n'
            ;;
    esac

    pick_trash_with_selector
}

unlock_custom_folder() {
    printf '\n'

    case "$UI_LANG" in
        pt)
            printf '=== Selecionar pasta para desbloquear ===\n\n'
            printf 'Recomendação: trabalhe preferencialmente dentro de\n'
            printf '"No Meu iPhone / No Meu iPad" ou "iCloud Drive".\n\n'
            printf 'Todos os itens dentro da pasta escolhida serão processados\n'
            printf 'recursivamente. Nenhum arquivo será apagado.\n\n'
            printf 'Pressione ENTER para abrir o seletor...'
            ;;
        es)
            printf '=== Seleccionar carpeta para desbloquear ===\n\n'
            printf 'Recomendación: trabaja preferiblemente dentro de\n'
            printf '"En mi iPhone / En mi iPad" o "iCloud Drive".\n\n'
            printf 'Todos los elementos dentro de la carpeta elegida se procesarán\n'
            printf 'de forma recursiva. No se eliminará ningún archivo.\n\n'
            printf 'Presiona ENTER para abrir el selector...'
            ;;
        *)
            printf '=== Select folder to unlock ===\n\n'
            printf 'Recommended: work inside\n'
            printf '"On My iPhone / On My iPad" or "iCloud Drive".\n\n'
            printf 'All items inside the selected folder will be processed\n'
            printf 'recursively. No files will be deleted.\n\n'
            printf 'Press ENTER to open the picker...'
            ;;
    esac

    IFS= read -r _ || return 0

    if ! select_folder_safely; then
        printf '\n'

        case "$UI_LANG" in
            pt)
                printf 'Não foi possível identificar a pasta selecionada com segurança.\n'
                printf 'Nada foi alterado.\n\n'
                printf 'Como alternativa, execute pickFolder no prompt, selecione\n'
                printf 'a pasta e então execute o script novamente.\n'
                ;;
            es)
                printf 'No se pudo identificar con seguridad la carpeta seleccionada.\n'
                printf 'No se realizó ningún cambio.\n\n'
                printf 'Como alternativa, ejecuta pickFolder en la terminal, selecciona\n'
                printf 'la carpeta y vuelve a ejecutar este script.\n'
                ;;
            *)
                printf 'The selected folder could not be safely identified.\n'
                printf 'Nothing was changed.\n\n'
                printf 'As a workaround, run pickFolder at the prompt, select\n'
                printf 'the folder, then run this script again.\n'
                ;;
        esac

        return 1
    fi

    target="$SELECTED_FOLDER"

    printf '\n'

    case "$UI_LANG" in
        pt)
            printf 'Pasta selecionada:\n%s\n\n' "$target"
            printf 'Deseja desbloquear esta pasta e todo o conteúdo dela?\n'
            printf '  [S] Sim\n'
            printf '  [N] Cancelar\n\n'
            printf '> '
            ;;
        es)
            printf 'Carpeta seleccionada:\n%s\n\n' "$target"
            printf '¿Deseas desbloquear esta carpeta y todo su contenido?\n'
            printf '  [S] Sí\n'
            printf '  [N] Cancelar\n\n'
            printf '> '
            ;;
        *)
            printf 'Selected folder:\n%s\n\n' "$target"
            printf 'Unlock this folder and all of its contents?\n'
            printf '  [Y] Yes\n'
            printf '  [N] Cancel\n\n'
            printf '> '
            ;;
    esac

    IFS= read -r confirm || return 0

    case "$UI_LANG" in
        pt)
            case "$confirm" in
                s|S|sim|Sim|SIM)
                    unlock_target "$target"
                    ;;
                *)
                    printf '\nOperação cancelada. Nada foi alterado.\n'
                    ;;
            esac
            ;;
        es)
            case "$confirm" in
                s|S|sí|Sí|si|Si|SI|SÍ)
                    unlock_target "$target"
                    ;;
                *)
                    printf '\nOperación cancelada. No se realizó ningún cambio.\n'
                    ;;
            esac
            ;;
        *)
            case "$confirm" in
                y|Y|yes|Yes|YES)
                    unlock_target "$target"
                    ;;
                *)
                    printf '\nOperation canceled. Nothing was changed.\n'
                    ;;
            esac
            ;;
    esac
}

show_menu() {
    while :; do
        printf '\n'
        printf '========================================\n'
        printf '   iOS/iPadOS File Unlocker v%s\n' "$VERSION"
        printf '========================================\n\n'

        case "$UI_LANG" in
            pt)
                printf 'Remove bloqueios e restaura permissões.\n'
                printf 'NENHUM arquivo é apagado por esta ferramenta.\n\n'
                printf 'Use preferencialmente itens em\n'
                printf '"No Meu iPhone / No Meu iPad" ou "iCloud Drive".\n\n'
                printf '  [1] Desbloquear Lixeira\n'
                printf '  [2] Selecionar pasta para desbloquear\n'
                printf '  [3] Alterar idioma\n'
                printf '  [0] Sair\n\n'
                printf '> '
                ;;
            es)
                printf 'Quita bloqueos de archivo y restaura permisos.\n'
                printf 'Esta herramienta NO elimina ningún archivo.\n\n'
                printf 'Recomendado para elementos dentro de\n'
                printf '"En mi iPhone / En mi iPad" o "iCloud Drive".\n\n'
                printf '  [1] Desbloquear Papelera\n'
                printf '  [2] Seleccionar carpeta para desbloquear\n'
                printf '  [3] Cambiar idioma\n'
                printf '  [0] Salir\n\n'
                printf '> '
                ;;
            *)
                printf 'Removes file locks and restores permissions.\n'
                printf 'NO files are deleted by this tool.\n\n'
                printf 'Recommended for items inside\n'
                printf '"On My iPhone / On My iPad" or "iCloud Drive".\n\n'
                printf '  [1] Unlock Trash\n'
                printf '  [2] Select folder to unlock\n'
                printf '  [3] Change language\n'
                printf '  [0] Exit\n\n'
                printf '> '
                ;;
        esac

        IFS= read -r option || break

        case "$option" in
            1)
                unlock_trash
                pause_screen
                ;;
            2)
                unlock_custom_folder
                pause_screen
                ;;
            3)
                choose_language || true
                ;;
            0)
                case "$UI_LANG" in
                    pt)
                        printf '\nSaindo.\n'
                        ;;
                    es)
                        printf '\nSaliendo.\n'
                        ;;
                    *)
                        printf '\nExiting.\n'
                        ;;
                esac
                break
                ;;
            *)
                case "$UI_LANG" in
                    pt)
                        printf '\nOpção inválida.\n'
                        ;;
                    es)
                        printf '\nOpción no válida.\n'
                        ;;
                    *)
                        printf '\nInvalid option.\n'
                        ;;
                esac
                ;;
        esac
    done
}

sync_pwd
START_DIR="$REAL_PWD"

case "${1:-}" in
    --language|--lang|--reset-language)
        if ! choose_language; then
            if ! load_language; then
                exit 0
            fi
        fi
        ;;
    --help|-h)
        script_name="${0##*/}"
        printf 'iOS/iPadOS File Unlocker v%s\n\n' "$VERSION"
        printf 'Usage:\n'
        printf '  sh %s\n' "$script_name"
        printf '  sh %s --language\n\n' "$script_name"
        printf 'Language preference file:\n'
        printf '  %s\n' "$CONFIG_FILE"
        exit 0
        ;;
    *)
        if ! load_language; then
            if ! choose_language; then
                exit 0
            fi
        fi
        ;;
esac

check_commands
show_menu
restore_dir "$START_DIR"
