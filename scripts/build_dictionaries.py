#!/usr/bin/env python3
"""Turn FrequencyWords lists into the compact lists the keyboard loads.

usage: build_dictionaries.py RU_50K EN_50K OUT_DIR
Output lines are "word count", most frequent first.
Needs hunspell with the ru_RU and en_US dictionaries (apt: hunspell hunspell-ru
hunspell-en-us), used only to spot misspellings in the source lists.
"""
import re
import subprocess
import sys
from pathlib import Path

RU = re.compile(r"^[а-яё]+(-[а-яё]+)*$")
EN = re.compile(r"^[a-z]+$")
RU_SINGLE = set("авиксоуяж")
EN_SINGLE = set("ai")
# The source splits contractions ("don" + "'t"), so they are restored here with
# rough counts. Bare fragments are dropped.
EN_FRAGMENTS = {"don", "didn", "doesn", "isn", "wasn", "couldn", "wouldn", "shouldn",
                "aren", "weren", "haven", "hasn", "hadn", "ain", "ll", "ve", "re", "gonna't"}
EN_CONTRACTIONS = {
    "i'm": 3500000, "don't": 3900000, "it's": 3300000, "you're": 1900000, "that's": 1700000,
    "i'll": 1200000, "can't": 1000000, "didn't": 950000, "we're": 900000, "he's": 850000,
    "i've": 850000, "what's": 800000, "let's": 700000, "there's": 600000, "she's": 500000,
    "they're": 450000, "i'd": 450000, "won't": 400000, "isn't": 380000, "doesn't": 380000,
    "you've": 330000, "we'll": 330000, "you'll": 330000, "wasn't": 260000, "we've": 250000,
    "couldn't": 220000, "wouldn't": 210000, "haven't": 210000, "who's": 170000, "aren't": 150000,
    "he'll": 140000, "you'd": 140000, "where's": 130000, "shouldn't": 100000, "they'll": 95000,
    "how's": 95000, "it'll": 90000, "she'll": 85000, "here's": 170000, "he'd": 80000,
    "they've": 80000, "hasn't": 75000, "weren't": 75000, "we'd": 70000, "hadn't": 45000,
    "she'd": 45000, "they'd": 45000,
}
# Forms typed without the apostrophe. Left out so that they get corrected.
EN_BARE = {w.replace("'", "") for w in EN_CONTRACTIONS} - {
    "ill", "well", "wed", "hell", "shell", "id", "shed", "its", "were", "lets"}


# Real words that the spelling dictionaries reject.
KEEP = {"срать", "лесли", "iphone", "mould", "homie", "somethin", "shoulda", "coulda"}


def load(path):
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        word, _, count = line.rpartition(" ")
        yield word, int(count)


def misspelled(words, dictionary):
    """Words hunspell rejects in lower case and capitalised."""
    def rejected(items):
        run = subprocess.run(["hunspell", "-d", dictionary, "-i", "UTF-8", "-l"],
                             input="\n".join(items), capture_output=True, text=True, check=True)
        return set(run.stdout.split())
    bad = rejected(words) & set(words)  # hunspell reports parts of hyphenated words
    bad_capitalised = rejected([w.capitalize() for w in bad])
    return {w for w in bad if w.capitalize() in bad_capitalised}


def neighbours(word, alphabet):
    for i in range(len(word) + 1):
        head, tail = word[:i], word[i:]
        if tail:
            yield head + tail[1:]
            for c in alphabet:
                yield head + c + tail[1:]
        if len(tail) > 1:
            yield head + tail[1] + tail[0] + tail[2:]
        for c in alphabet:
            yield head + c + tail


def drop_typos(words, dictionary, alphabet):
    """Subtitles are full of typos. Slang and names stay: a word goes only when a
    correctly spelled neighbour is far more common."""
    bad = misspelled(list(words), dictionary)
    good = {w: c for w, c in words.items() if w not in bad}
    typos = {w for w in bad - KEEP if len(w) > 4
             and any(good.get(n, 0) > 80 * words[w] for n in neighbours(w, alphabet))}
    # "обьяснить" is never anything but a misspelling of "объяснить".
    typos |= {w for w in bad if "ь" in w and good.get(w.replace("ь", "ъ", 1), 0)}
    print("dropped", len(typos), "typos, for example", sorted(typos, key=lambda w: -words[w])[:40])
    return {w: c for w, c in words.items() if w not in typos}


def build_ru(path):
    words = {w: c for w, c in load(path)
             if RU.match(w) and len(w) <= 24 and (len(w) > 1 or w in RU_SINGLE)}
    return drop_typos(words, "ru_RU", "абвгдеёжзийклмнопрстуфхцчшщъыьэюя")


def build_en(path):
    words = {w: c for w, c in load(path)
             if EN.match(w) and len(w) <= 24 and (len(w) > 1 or w in EN_SINGLE)
             and w not in EN_FRAGMENTS and w not in EN_BARE}
    words = drop_typos(words, "en_US", "abcdefghijklmnopqrstuvwxyz")
    words.update(EN_CONTRACTIONS)
    return words


def main():
    ru, en, out = sys.argv[1:4]
    for name, words in (("ru", build_ru(ru)), ("en", build_en(en))):
        ranked = sorted(words.items(), key=lambda kv: (-kv[1], kv[0]))
        text = "".join(f"{w} {c}\n" for w, c in ranked)
        Path(out, f"{name}.txt").write_text(text, encoding="utf-8")
        print(name, len(ranked))


if __name__ == "__main__":
    main()
