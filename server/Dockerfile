# Solar Kart race server (headless Godot). Build context = repo root.
# Only the server scripts + track data go in: no art, so the image is small.
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7-stable
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget unzip libfontconfig1 \
 && rm -rf /var/lib/apt/lists/*
RUN wget -q "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp/godot \
 && mv "/tmp/godot/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip

WORKDIR /app
COPY server/project.godot ./project.godot
COPY solar-kart/Game/Scripts/Net/NetProto.gd \
     solar-kart/Game/Scripts/Net/NetTrack.gd \
     solar-kart/Game/Scripts/Net/NetServer.gd      solar-kart/Game/Scripts/Net/NetRoom.gd \
     solar-kart/Game/Scripts/Net/OnlineServer.gd   solar-kart/Game/Scripts/Net/NetAuth.gd \
     ./Game/Scripts/Net/
COPY solar-kart/Game/Scenes/Net/OnlineServer.tscn ./Game/Scenes/Net/
COPY solar-kart/Game/Data/Tracks/ ./Game/Data/Tracks/

# Builds Godot's class list (.godot/) so class_name scripts resolve at runtime.
RUN godot --headless --path /app --import || true

# Render (and most hosts) pass the port in $PORT. The server reads it.
ENV PORT=10000
ENV SERVER_ARGS="--min=2 --wait=20 --track=rotate"
# Leaderboard (set these in Render > Environment, never in this file):
#   SESSION_SECRET  same value as on Vercel: lets the server check players' wallet sign-ins
#   RESULTS_URL     https://<your site>/api/results
#   RESULTS_SECRET  same value as on Vercel
EXPOSE 10000
CMD godot --headless --path /app -- $SERVER_ARGS
