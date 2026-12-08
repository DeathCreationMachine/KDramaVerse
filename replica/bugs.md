# Bugs found
- B01 (fixed): users could edit like/comment/reply counters through table grants. Fixed with the `guard_counters` trigger, which also covers v1 threads.
- B02 (fixed): blocks RLS hid block rows inside follow/comment policies. Fixed with security-definer `blocked_between`.
- B03 (fixed): white text on rose buttons failed AA contrast. Switched to plum-deep text.
