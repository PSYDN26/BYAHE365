# New order sound (B365-072)

`new_order.mp3` says: beep, "New order, new order", beep. It is in two places (keep them the same):
`packages/byahe_notify/assets/sounds/` (web) and `packages/byahe_notify/android/src/main/res/raw/` (Android).

The beeps are generated. The voice is Festival with `cmu_us_slt_arctic_hts` (Carnegie Mellon University, 2003), free for commercial use.

    sudo apt-get install festival festvox-us-slt-hts ffmpeg   # and: pip install numpy
    echo "New order. New order." | text2wave -eval "(voice_cmu_us_slt_arctic_hts)" -o voice.wav
    python3 tools/sound/make_new_order.py voice.wav out.wav
    ffmpeg -i out.wav -c:a libmp3lame -b:a 96k new_order.mp3
