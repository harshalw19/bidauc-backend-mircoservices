# Firebase Auth emulator for local dev and CI (Playwright).
# Auth emulator is pure Node — no Java needed (only Firestore/Database need a JRE).
FROM node:22-alpine

# Pinned: emulator behaviour changes between firebase-tools releases
RUN npm install -g firebase-tools@15.39.0 && npm cache clean --force

WORKDIR /emulator
COPY firebase.json .

RUN addgroup -S emu && adduser -S emu -G emu && chown -R emu:emu /emulator
USER emu

EXPOSE 9099 4000

# demo-* project IDs are emulator-only: nothing can leak to a real project.
CMD ["firebase", "emulators:start", "--only", "auth", "--project", "demo-bidauc"]
