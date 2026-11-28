import sys
# BUG: after formatting, accept ANY detected filesystem instead of requiring ext4 (the post-format check is gone)
p=sys.argv[1]; s=open(p).read()
a='[ "$det" = ext4 ] || die "$fn: after formatting the partition reads as'
assert a in s; s=s.replace(a,'[ -n "$det" ] || die "$fn: after formatting the partition reads as'); open(p,'w').write(s)
