# Рисует звуки ракеты и бомбы в assets/audio: python3 tool/make_bonus_sounds.py
import wave

import numpy as np

RATE = 22050
rng = np.random.default_rng(5)


def seconds(length):
    return np.arange(int(length * RATE)) / RATE


def glide(frequency):
    return np.sin(2 * np.pi * np.cumsum(frequency) / RATE)


def filtered(noise, cutoff, damping, low):
    """Фильтр с переменной частотой среза: низкие частоты или полоса."""
    lows = band = 0.0
    result = np.empty_like(noise)
    factor = 2 * np.sin(np.pi * cutoff / RATE)
    for i, sample in enumerate(noise):
        lows += factor[i] * band
        high = sample - lows - damping * band
        band += factor[i] * high
        result[i] = lows if low else band
    return result


def save(name, sound, peak):
    edge = int(0.004 * RATE)
    sound[:edge] *= np.linspace(0, 1, edge)
    edge = int(0.02 * RATE)
    sound[-edge:] *= np.linspace(1, 0, edge)
    sound = sound / np.abs(sound).max() * peak
    with wave.open(f'assets/audio/{name}.wav', 'wb') as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype('<i2').tobytes())


# Ракета: шипение поднимается вместе с тоном от соль до соль октавой выше.
t = seconds(0.5)
u = t / 0.5
hiss = filtered(rng.uniform(-1, 1, len(t)), 450 + 3000 * u**1.4, 0.45, low=False)
hiss = hiss * np.minimum(1, t / 0.05) * (1 - u) ** 1.3
tone = glide(392 * 2 ** (1.0 * u**0.8)) * np.minimum(1, t / 0.02) * (1 - u) ** 2
tone += 0.3 * glide(784 * 2 ** (1.0 * u**0.8)) * np.minimum(1, t / 0.02) * (1 - u) ** 3
save('rocket', hiss / np.abs(hiss).max() * 0.75 + tone * 0.55, 0.42)

# Бомба: мягкий удар, глухой выдох и три ноты осыпающихся искр.
t = seconds(0.75)
thump = np.tanh(2.2 * glide(70 + 170 * np.exp(-t / 0.045)) * np.exp(-t / 0.15))
puff = filtered(rng.uniform(-1, 1, len(t)), 180 + 2600 * np.exp(-t / 0.07), 0.8, low=True)
puff = puff * np.exp(-t / 0.13)
sound = thump * 0.8 + puff / np.abs(puff).max() * 0.6
for note, delay in [(1046.5, 0.10), (880, 0.17), (783.99, 0.24)]:
    s = t - delay
    on = (s > 0) & (s < 0.4)
    tones = np.sin(2 * np.pi * note * s[on]) + 0.3 * np.sin(4 * np.pi * note * s[on])
    sound[on] += 0.2 * np.minimum(1, s[on] / 0.005) * (1 - s[on] / 0.4) ** 2 * tones
save('bomb', sound, 0.6)
