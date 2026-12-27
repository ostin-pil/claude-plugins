# Skip YAML front matter in prose-mint

- done_when: a file whose front matter has a long folded value gets no hard-wrap hits from it, and an ignore pragma right after the front matter works

Reproduced in session 16: twelve folded lines gave eleven hits. The pragma is read only
from the first ten lines, so a long front matter hides it. The release that would carry
this is issue #49.
