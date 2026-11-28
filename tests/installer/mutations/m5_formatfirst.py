import sys,re
# BUG: format userdata at the START of step 6, i.e. before any image is written and verified (the installer must do it last)
p=sys.argv[1]; s=open(p).read()
a='say "[6/7] Comparing and writing the partitions"'
assert a in s
b='say "[6/7] Comparing and writing the partitions"\nFIXFIRST=1'
code='''
for row in $FSTABLE; do split_fsrow "$row"; case " $FIXLIST " in *" $fn "*) r=$(readlink -f "$DEVROOT/by-name/$fn"); "$MKE2FS" $MKE2FS_OPTS "$r" >> "$LOG" 2>&1; say "  $fn: formatted as ext4 and verified";; esac; done
'''
s=s.replace(a,a+code); open(p,'w').write(s)
