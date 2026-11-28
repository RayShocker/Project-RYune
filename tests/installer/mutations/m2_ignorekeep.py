import sys
# BUG: the keep-data flag (/tmp/v14_keep_data) is ignored, so userdata is formatted anyway
p=sys.argv[1]; s=open(p).read()
a='elif [ -f "$KEEPFLAG" ]; then\n    PENDING="$FIXLIST"'
assert a in s; s=s.replace(a,'elif false; then\n    PENDING="$FIXLIST"'); open(p,'w').write(s)
