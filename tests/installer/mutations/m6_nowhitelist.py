import sys
# a report-only row gets treated as fixable
p=sys.argv[1]; s=open(p).read()
a='         WARNLIST="$WARNLIST $fn"'
assert a in s; s=s.replace(a,'         FIXLIST="$FIXLIST $fn"'); open(p,'w').write(s)
