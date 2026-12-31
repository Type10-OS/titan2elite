#!/system/bin/sh
# Writes a copy of the vendor's call volume table with a wider range, 29 to 4 dB of attenuation
# instead of 22 to 4, to $1/SpeechVol_AudioParam.xml. t2e-call-volume.rc mounts it over the original.
in=${2:-/vendor/etc/audio_param/SpeechVol_AudioParam.xml}
out=$1/SpeechVol_AudioParam.xml
stock='name="dl_gain" value="22,19,16,13,10,7,4"'
ours='name="dl_gain" value="29,24,19,14,9,4,4"'

# Earpiece, hearing aid mode and speaker. Any other table is left as it is.
[ "$(grep -c "$stock" "$in")" = 3 ] || exit 0
umask 022
sed "s/$stock/$ours/" "$in" > "$out.new" && mv "$out.new" "$out"
