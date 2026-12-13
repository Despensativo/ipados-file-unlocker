<p align="center">
  <img src="assets/ipados-file-unlocker-banner.jpg" alt="iOS / iPadOS File Unlocker Hero Banner" width="100%">
</p>

# iOS / iPadOS File Unlocker

[English](#what-this-fixes) · [Português (PT-BR)](#português-pt-br) · [Español (ES)](#español-es)

A small workaround for **locked files that cannot be deleted or restored in the Files app**, including files stuck in **Recently Deleted / Apagados / Eliminados** with errors such as **OSStatus -45**.

Designed for **iPhone and iPad** using [a-Shell](https://github.com/holzschu/a-shell).

> **Safety:** `ipados-file-unlocker.sh` does **not delete files**. It only removes file-lock flags and restores owner read/write permissions. Deletion or restoration is still done manually in Apple's Files app.

> **Keywords / SEO**: iOS locked files, iPadOS OSStatus -45, cannot delete files in Files app, Files app stuck recently deleted, chflags uchg fix iOS, a-Shell file permissions repair, fix error -45 iPad, apagar arquivos bloqueados iPad, eliminar archivos bloqueados iPad, desbloquear papelera iPadOS.

## What this fixes

This workaround is useful when a file is visible in Files but:

- cannot be permanently deleted;
- cannot be restored from Recently Deleted;
- causes `OSStatus -45`;
- came from a camera/SD card as a protected or read-only file;
- stays locked even after the original card has been formatted.

The core repair commands are:

```sh
chflags -R nouchg .
chmod -R u+rwX .
```

They remove the user immutable/locked flag and restore owner read/write permissions recursively.

---

## Quick manual fix

Use this first if you only need to fix the problem once.

1. Install and open **a-Shell**.
2. Run:

```sh
pickFolder
```

3. In the picker, select the root **On My iPhone / On My iPad**.
4. If you are fixing Recently Deleted, enter the hidden trash folder:

```sh
cd .Trash
```

5. Unlock everything inside it:

```sh
chflags -R nouchg .
chmod -R u+rwX .
```

6. Return to **Files → Recently Deleted** and delete or restore the files normally.

### Unlock a normal folder

Run `pickFolder`, select the affected folder, then:

```sh
chflags -R nouchg .
chmod -R u+rwX .
```

No delete command is used.

---

## Reusable script

If the problem happens repeatedly, use `ipados-file-unlocker.sh`.

The script provides:

- **Unlock Trash** (detects authorized roots automatically and unlocks immediately; if no `.Trash` root is authorized yet, opens the folder picker for **On My iPhone / On My iPad**, **iCloud Drive**, or external storage, with retry if `.Trash` is not in the selected folder)
- **Select folder to unlock** (resets to a-Shell's local `Documents` directory before opening `pickFolder` and syncs the real working directory via `cd -P .` so picking works reliably from any folder)
- **Português (PT-BR) / English (EN) / Español (ES)** interface
- persistent language preference
- confirmation before changing a selected folder
- two-pass recursive unlock for nested locked/non-traversable subdirectories
- pure POSIX `sh` implementation with no nested subshells, heredocs, or `sed`/`grep` pipes (avoiding `dash_iOS` pipe deadlocks in a-Shell)
- no `rm`, `rmdir`, `unlink`, or other delete commands

### Quick install from a-Shell

From the a-Shell Documents folder:

```sh
curl -L https://raw.githubusercontent.com/Despensativo/ipados-file-unlocker/main/ipados-file-unlocker.sh -o ipados-file-unlocker.sh
sh ipados-file-unlocker.sh
```

### Recommended setup

Keep the script inside the **a-Shell Documents folder** so a-Shell can always access it.

Run:

```sh
sh ipados-file-unlocker.sh
```

On first launch, choose **Português (PT-BR)**, **English (EN)**, or **Español (ES)**. The choice is saved and can later be changed from the main menu or with `sh ipados-file-unlocker.sh --language`.

### a-Shell `pickFolder` note

Older a-Shell builds can keep the shell's cached `pwd` unchanged after `pickFolder` runs inside a script, or get stuck in the document picker if `pickFolder` is launched while already inside an external File Provider folder.

`v1.1.0` works around both automatically by switching to a-Shell's local `Documents` directory before invoking `pickFolder`, forcing a physical working-directory refresh (`cd -P .`) afterward, and falling back to `showmarks` without nested subshells or pipes.

If you ever need to authorize the root manually first:

```sh
pickFolder
```

Select **On My iPhone / On My iPad** (or **iCloud Drive**), then run the script again:

```sh
sh ipados-file-unlocker.sh
```

a-Shell bookmarks folders selected with `pickFolder`, so later runs can reuse that authorization immediately.

### Running local tests (macOS)

```sh
sh tests/test_unlocker.sh
```

---

## Why this can happen

A protected file from a camera or external storage can arrive on iOS/iPadOS carrying a locked/read-only state.

Apple's `OSStatus -45` corresponds to a locked-file condition. In some cases, Files can move the item into Recently Deleted, but then fails to restore or permanently delete it.

This workaround removes the lock and restores write permission; **Files itself remains responsible for deleting/restoring the item**.

---

## Compatibility

- iPhone — iOS
- iPad — iPadOS
- a-Shell
- Files — On My iPhone / On My iPad, iCloud Drive (local copies), and external storage

The workaround was developed from a real iPadOS 27 case. The same File Provider + a-Shell mechanism is available on iPhone as well.

---

# Português (PT-BR)

Este projeto é uma solução simples para **arquivos bloqueados que não podem ser apagados ou restaurados no app Arquivos**, inclusive itens presos em **Apagados** com erros como **OSStatus -45**.

Funciona com **iPhone e iPad** usando o [a-Shell](https://github.com/holzschu/a-shell).

> **Segurança:** o script `ipados-file-unlocker.sh` **não apaga nenhum arquivo**. Ele apenas remove flags de bloqueio e restaura permissões de leitura e escrita. Depois disso, você apaga ou restaura normalmente pelo app Arquivos.

## Solução manual rápida

No a-Shell:

```sh
pickFolder
```

Selecione a raiz **No Meu iPhone / No Meu iPad**.

Para reparar a Lixeira:

```sh
cd .Trash
chflags -R nouchg .
chmod -R u+rwX .
```

Depois volte para:

**Arquivos → Apagados**

e tente apagar ou restaurar normalmente.

Para uma pasta comum, use `pickFolder`, selecione a pasta problemática e execute apenas:

```sh
chflags -R nouchg .
chmod -R u+rwX .
```

## Para quem precisa repetir a correção

Você pode baixar direto pelo a-Shell:

```sh
curl -L https://raw.githubusercontent.com/Despensativo/ipados-file-unlocker/main/ipados-file-unlocker.sh -o ipados-file-unlocker.sh
sh ipados-file-unlocker.sh
```

Ou, se o arquivo já estiver salvo:

```sh
sh ipados-file-unlocker.sh
```

O menu possui:

```text
[1] Desbloquear Lixeira
[2] Selecionar pasta para desbloquear
[3] Alterar idioma
[0] Sair
```

O script oferece interface em **Português (PT-BR)**, **English (EN)** e **Español (ES)**, salvando o idioma escolhido (também alterável pelo menu ou com `--language`). A opção `[1]` localiza e desbloqueia a Lixeira automaticamente quando a raiz já está autorizada, mesmo estando dentro de outra pasta no a-Shell — e abre o seletor automaticamente caso nenhuma `.Trash` esteja acessível ainda (**No Meu iPhone / No Meu iPad**, **iCloud Drive** ou armazenamento externo). A opção `[2]` solicita confirmação antes de aplicar alterações recursivas. O script não contém comandos de exclusão.

## Importante

Trabalhe preferencialmente dentro de **No Meu iPhone / No Meu iPad** ou **iCloud Drive** e confira a pasta selecionada antes de confirmar alterações recursivas.

---

# Español (ES)

Este proyecto es una solución práctica para **archivos bloqueados que no se pueden eliminar ni restaurar en la app Archivos**, incluidos los elementos atascados en **Eliminados** (Papelera) con errores como **OSStatus -45**.

Funciona en **iPhone y iPad** mediante [a-Shell](https://github.com/holzschu/a-shell).

> **Seguridad:** el script `ipados-file-unlocker.sh` **no elimina ningún archivo**. Solo quita los atributos de bloqueo y restaura los permisos de lectura y escritura del propietario. Después puedes eliminar o restaurar los elementos normalmente desde la app Archivos.

## Solución manual rápida

En a-Shell:

```sh
pickFolder
```

Selecciona la raíz **En mi iPhone / En mi iPad**.

Para reparar la Papelera:

```sh
cd .Trash
chflags -R nouchg .
chmod -R u+rwX .
```

Luego vuelve a:

**Archivos → Eliminados**

e intenta eliminar o restaurar los archivos normalmente.

Para una carpeta normal, ejecuta `pickFolder`, selecciona la carpeta afectada y ejecuta únicamente:

```sh
chflags -R nouchg .
chmod -R u+rwX .
```

## Script reutilizable

Puedes descargarlo directamente desde a-Shell:

```sh
curl -L https://raw.githubusercontent.com/Despensativo/ipados-file-unlocker/main/ipados-file-unlocker.sh -o ipados-file-unlocker.sh
sh ipados-file-unlocker.sh
```

O, si ya tienes el archivo guardado:

```sh
sh ipados-file-unlocker.sh
```

El menú incluye:

```text
[1] Desbloquear Papelera
[2] Seleccionar carpeta para desbloquear
[3] Cambiar idioma
[0] Salir
```

El script cuenta con interfaz en **Português (PT-BR)**, **English (EN)** y **Español (ES)**, y guarda tu preferencia de idioma (también puedes cambiarla desde el menú o con `--language`). La opción `[1]` detecta y desbloquea la Papelera directamente cuando la raíz ya está autorizada, incluso si estás dentro de otra carpeta en a-Shell; si todavía no hay ninguna `.Trash` accesible, abre el selector automáticamente (**En mi iPhone / En mi iPad**, **iCloud Drive** o almacenamiento externo). La opción `[2]` pide confirmación (`s` / `sí`) antes de aplicar cambios recursivos. El script no contiene comandos de eliminación.

## Importante

Trabaja preferiblemente dentro de **En mi iPhone / En mi iPad** o **iCloud Drive** y verifica la carpeta seleccionada antes de confirmar cambios recursivos.

---

## Disclaimer

Use at your own risk. Permission and flag changes are recursive inside the selected folder. Always verify the selected location before confirming.

## License

MIT
