# Solar Kart audio generator

Renders every game sound and the soundtrack (all original, made in code).

Needs Python 3 with: numpy, scipy, numba, soundfile, matplotlib; and ffmpeg on PATH.

    python music.py            # menu theme, race theme (+ final-lap version), stings
    python sfx.py              # engine, effects, UI, horns, ambience
    python sfx.py engine ui    # only some groups

Output paths are set at the top of music.py / sfx.py (OUT). Point them at
solar-kart/Game/Assets/audio/ before running. Loudness targets per sound are
in sfx.py (TARGET); music levels in music.py (the `bus` tables).
