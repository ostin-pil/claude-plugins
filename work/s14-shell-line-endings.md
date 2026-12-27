# Keep shell scripts on LF in a Windows checkout

- done_when: the manifest's shellcheck command passes on a Windows checkout with `core.autocrlf` on

Every script fails SC1017 there today, because the checkout gives it CRLF. A
`.gitattributes` with `*.sh text eol=lf` should do it. The committed bytes are LF
already.
