#!/bin/zsh
# shoot.sh <phone|pad>: every still, light and dark
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; cd ${0:A:h}; k=$1; U=$(cat $k.id); ID=com.rabiats.lanternapp
xcrun simctl install $U ~/.local/src/lantern-film-dd/Build/Products/Debug-iphonesimulator/Lantern.app
for look in light dark; do xcrun simctl ui $U appearance $look; sleep 1
 while read n a; do
  xcrun simctl launch --terminate-running-process $U $ID --preview ${=a} >/dev/null; sleep ${T:-6}
  xcrun simctl io $U screenshot cap/$k-$n-$look.png >/dev/null 2>&1
 done <<'L'
home
rainbow --scene=rainbow
steps --screen=tire-steps
helpers --screen=helpers
device --screen=device
share --scene=haiku --screen=share
chats --screen=chats --scene=rainbow
L
done; echo $k done
