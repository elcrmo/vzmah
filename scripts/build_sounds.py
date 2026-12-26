# Writes the key sounds in Sounds/: short clicks made from scratch, no recordings.
import math, random, struct, sys, wave
rate = 44100
def write(name, samples):
    with wave.open(f'{sys.argv[1]}/{name}.wav', 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(rate)
        peak = max(abs(s) for s in samples) or 1
        f.writeframes(b''.join(struct.pack('<h', int(s / peak * 26000)) for s in samples))
def tone(freq, length, decay, noise=0.0, seed=1):
    random.seed(seed)
    out = []
    for i in range(int(rate * length)):
        t = i / rate
        attack = min(1, i / 40)
        out.append(attack * math.exp(-t / decay) * (math.sin(2 * math.pi * freq * t) + noise * random.uniform(-1, 1)))
    return out
for kind, (freq, decay, noise) in {'click': (2400, 0.004, 1.2), 'knock': (190, 0.018, 0.15), 'typewriter': (1100, 0.009, 0.8)}.items():
    letter = tone(freq, 0.06, decay, noise)
    if kind == 'typewriter':
        letter = [a + 0.6 * b for a, b in zip(letter, tone(140, 0.06, 0.02, 0, 2))]
    write(f'{kind}-letter', letter)
    write(f'{kind}-delete', tone(freq * 0.7, 0.07, decay * 1.4, noise, 3))
    write(f'{kind}-other', tone(freq * 0.85, 0.06, decay * 1.2, noise, 4))
