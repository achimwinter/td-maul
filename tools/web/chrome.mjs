// Gemeinsamer Chrome-Start fuer alle Test-Skripte. IMMER stumm: WSLg leitet Browser-Ton ueber PulseAudio an den Windows-Ausgang
// des Entwicklers (headless=new nutzt echte Audioausgabe). --mute-audio + PULSE_SERVER=/dev/null verhindern das; der Audio-Graph
// (AudioContext, Analyser, AudioWorklet) laeuft trotzdem weiter und ist messbar. Lint: game/tests/core/test_tooling_mute.gd.
import { spawn } from 'node:child_process';
export function spawnChrome(chrome, args, opts = {}) {
  const env = { ...process.env, ...(opts.env || {}), PULSE_SERVER: '/dev/null', SDL_AUDIODRIVER: 'dummy', ALSA_CONFIG_PATH: '/dev/null' };
  return spawn(chrome, ['--mute-audio', ...args], { stdio: 'ignore', ...opts, env });
}
