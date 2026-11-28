import sys
# BUG: the ext4 magic is looked up one byte off, so a real ext4 is not recognised
p=sys.argv[1]; s=open(p).read()
a='"$(pr 1081 2)" != "$H_EXT4"'
assert a in s; s=s.replace(a,'"$(pr 1082 2)" != "$H_EXT4"'); open(p,'w').write(s)
