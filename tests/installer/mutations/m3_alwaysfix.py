import sys
# BUG: a partition that already holds the right filesystem is treated as wrong, so it is formatted every time
p=sys.argv[1]; s=open(p).read()
a='    *",$det,"*) say "  $fn ($fm): $det, OK'
assert a in s; s=s.replace(a,'    *",NOPE,"*) say "  $fn ($fm): $det, OK'); open(p,'w').write(s)
