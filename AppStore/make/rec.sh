#!/bin/zsh
# rec.sh <phone|pad> <name> <light|dark> <seconds> <app arguments>
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; cd ${0:A:h}; k=$1; n=$2; look=$3; w=$4; shift 4; U=$(cat $k.id); f=rec/$k-$n
xcrun simctl terminate $U com.rabiats.lanternapp 2>/dev/null; xcrun simctl ui $U appearance $look; sleep 1; rm -f $f.mov
xcrun simctl io $U recordVideo --codec h264 --force $f.mov 2>$f.log & p=$!
for i in {1..60}; do grep -q "Recording started" $f.log && break; sleep 0.2; done
xcrun simctl launch --terminate-running-process $U com.rabiats.lanternapp --preview "$@" >/dev/null
sleep $w; kill -INT $p; wait $p; ls -la $f.mov | awk '{print $5,$9}'
