# Make knowledge-kit's git hook templates work

- done_when: a test runs both templates under GNU and BSD sed, and a message with two trailers still parses as two after them

commit-msg uses `sed -i ''`, which fails every commit on Git for Windows and Linux.
prepare-commit-msg puts a blank line before Session-date, so git reads only that line
as a trailer and drops the ones above it. `git interpret-trailers` does both jobs.
