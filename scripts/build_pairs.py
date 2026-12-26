# Builds Dictionaries/{ru,en}-pairs.txt from orgtre/google-books-ngram-frequency (ngrams/2grams_*.csv)
# and Dictionaries/emoji-tones.txt with the emoji package. Usage: build_pairs.py <repo> <folder with the csv files>
import csv, sys, emoji
root = sys.argv[1]; ng = sys.argv[2]
alpha = {'russian': set('йцукенгшщзхфывапролджэячсмитьбюёъ-'), 'english': set("qwertyuiopasdfghjklzxcvbnm-'")}
for lang, code in [('russian', 'ru'), ('english', 'en')]:
    out = []
    with open(f'{ng}/2grams_{lang}.csv', encoding='utf-8') as f:
        for row in csv.DictReader(f):
            parts = row['ngram'].lower().split()
            if len(parts) != 2 or not all(p and set(p) <= alpha[lang] and p.strip("-'") for p in parts):
                continue
            out.append(f"{parts[0]} {parts[1]} {row['freq']}")
    open(f'{root}/Dictionaries/{code}-pairs.txt', 'w', encoding='utf-8').write('\n'.join(out) + '\n')
    print(code, len(out))
# Emoji that take a skin tone: the tone goes right after the first character.
tone = '\U0001F3FB'
bases = []
for line in open(f'{root}/Dictionaries/emoji.txt', encoding='utf-8'):
    for e in line.split():
        first, rest = e[0], e[1:]
        if rest.startswith('\ufe0f'): rest = rest[1:]
        if first + tone + rest in emoji.EMOJI_DATA: bases.append(e)
open(f'{root}/Dictionaries/emoji-tones.txt', 'w', encoding='utf-8').write(' '.join(bases) + '\n')
print('tones', len(bases), ' '.join(bases[:30]))
