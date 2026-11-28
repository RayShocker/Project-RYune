#!/bin/bash
# Repository hygiene: no personal paths or private data, English only, scripts executable and not hidden by .gitignore
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need python3 find grep
cd "$REPO" || exit 1
FILES=$(find . -type f ! -path './.git/*' ! -path './tests/installer/work/*' ! -name '*.pyc' | sort)
scan() { # scan DESCRIPTION EXTENDED-REGEX [-i]   -> FAIL if any file matches; shows where
  local d=$1 re=$2 opt=${3:-}; local hits; hits=$(printf '%s\n' $FILES | xargs grep -nHE $opt -- "$re" 2>/dev/null | grep -v 'tests/build/test_hygiene.sh')
  if [ -n "$hits" ]; then bad "$d"; printf '%s\n' "$hits" | head -5 | sed 's/^/        /'; else ok; fi; }
scan "no personal home path"                 '/home/rayshocker|/home/[a-z]+/port|C:\\Users\\[A-Za-z]|/mnt/c/Users/[A-Za-z]|/mnt/d/Firmware'
scan "no personal Windows user name"         '\bAbrar\b'
scan "no tilde-port paths (use \$PORT)"      '~/port'
scan "no IMEI / serial-like 15-digit number" '\b[0-9]{15}\b'
scan "no private name-origin text"           '[Jj]une|ulang tahun|birthday' -i
scan "no token or key material"              'ghp_[A-Za-z0-9]{20,}|BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY|github_pat_'
# development records (build notes, history, investigation) are not part of this repository
for f in docs/BUILD.md docs/HISTORY.md docs/BOOTLOOP-f2fs-vs-ext4.md; do
  [ -e "$f" ] && bad "$f is a development record and belongs outside this repository" || ok
done
h=$(find . -path ./.git -prune -o -type d -name history -print)
[ -z "$h" ] && ok || bad "a history folder is a development record: $h"
scan "no links to development records"       'docs/(BUILD|HISTORY|BOOTLOOP)|/history/'
scan "no investigation write-ups"            '[Hh]ow it was found|[Ww]hat was found, and how|bring-up conversation|[Dd]isassembl|decoded with llvm'
scan "no log or dump files"                  '^(-+ beginning of |\[ *[0-9]+\.[0-9]+\] )'
# Indonesian words that would show a script or doc was not translated. The file name CATATAN.txt that the builder reads is allowed.
words='tidak|sudah|berhenti|gagal|dengan|harus|jangan|pulihkan|cadangan|ponsel|keadaan|potongan|berbeda|selesai|hanya|untuk|karena|kalau|jika|bisa|lebih'
hits=$(printf '%s\n' $FILES | xargs grep -nHiwE -- "$words" 2>/dev/null | grep -v 'tests/build/test_hygiene.sh' | grep -v 'bringup: sementara, dibuang nanti')
if [ -n "$hits" ]; then bad "no untranslated Indonesian words"; printf '%s\n' "$hits" | head -8 | sed 's/^/        /'; else ok; fi
# shebang and executable bit on every script
for f in $(find patches tools installer tests/build -type f \( -name '*.sh' -o -name '*.py' \) | sort); do
  case "$(head -n1 "$f")" in '#!'*) ok;; *) case "$f" in installer/twrp/update-binary.in|tests/installer/fsimg.py|*/lib.sh) ok;; *) bad "$f has no shebang";; esac;; esac
done
for f in $(find patches tools -type f \( -name '*.sh' -o -name '*.py' \) | sort); do [ -x "$f" ] && ok || bad "$f is not executable"; done
# every script has a comment or docstring in its first lines that says what it is
for f in $(find patches tools -type f \( -name '*.sh' -o -name '*.py' \) | sort); do
  if head -n 6 "$f" | grep -qE '^#[^!]|"""|^# '; then ok; else bad "$f has no description at the top"; fi
done
# syntax
for f in $(find patches tools tests/build -type f -name '*.sh'); do bash -n "$f" 2>/dev/null && ok || bad "bash -n $f"; done
for f in $(find patches tools tests/build -type f -name '*.py'); do python3 -I -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$f" 2>/dev/null && ok || bad "python syntax $f"; done
# nothing the .gitignore would hide: copy the repository, git add -A, compare with the file list
if command -v git >/dev/null; then
  C=$W/copy; mkdir -p "$C"; tar -cf - --exclude=./.git --exclude=./tests/installer/work . | tar -xf - -C "$C"
  ( cd "$C" && git init -q . 2>/dev/null && git -c core.safecrlf=false add -A 2>/dev/null )
  want=$(printf '%s\n' $FILES | sed 's#^\./##' | sort); got=$(cd "$C" && git ls-files | sort)
  missing=$(comm -23 <(printf '%s\n' "$want") <(printf '%s\n' "$got"))
  if [ -z "$missing" ]; then ok; else bad ".gitignore hides files that belong in the repository:"; printf '%s\n' "$missing" | head -5 | sed 's/^/        /'; fi
  big=$(cd "$C" && git ls-files | xargs -d '\n' du -k 2>/dev/null | awk '$1>1024{print $2" ("$1" KB)"}')
  [ -z "$big" ] && ok || bad "files over 1 MB would be committed: $big"
else skip "git not installed"; fi
finish
