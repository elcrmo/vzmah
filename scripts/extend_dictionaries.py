#!/usr/bin/env python3
"""Add rarer and newer words to the lists that build_dictionaries.py wrote.

usage: extend_dictionaries.py DICTIONARIES_DIR
Needs wordfreq, pymorphy3, pymorphy3-dicts-ru (pip) and hunspell with en_US (apt).
Run it on freshly built lists: words already there keep their counts. Then run mark_names.py.
"""
import sys
from pathlib import Path

import pymorphy3
import wordfreq

from build_dictionaries import EN, EN_BARE, EN_FRAGMENTS, RU, load, misspelled, neighbours

RU_ALPHABET = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
EN_ALPHABET = "abcdefghijklmnopqrstuvwxyz"
# Share of all text below which a word is left out, and the share an unknown word
# (a name, slang) needs to be believed.
RARE = {"ru": 5e-8, "en": 2e-8}
UNKNOWN = 4e-7
# Nouns with this count or more get all their cases.
COMMON_NOUN = 25
# Words too new for the sources; all their forms are added.
RU_NEW = """
репозиторий коммит деплой нейросеть нейросетка фреймворк дедлайн скриншот скрин плагин
мессенджер чат-бот чатбот промпт токен бэкенд фронтенд бэкап апдейт апгрейд даунгрейд релиз
хотфикс баг фича тикет таск спринт стендап созвон митап воркшоп вебинар подкаст стрим стример
сторис рилс лайк дизлайк репост хештег подписчик донат донатер фолловер блогер тиктокер
инфлюенсер маркетплейс кэшбэк каршеринг коворкинг аутсорс аутсорсинг фриланс фрилансер
удалёнка релокация релокант ноут ноутбук смартфон смарт-часы айфон андроид виндовс линукс
вайфай блютус роутер павербанк пауэрбанк наушник аккаунт логин пароль дашборд виджет интерфейс
эмодзи стикер стикерпак гифка мем кликбейт хайп кринж краш вайб чилл рофл изи жиза душнила
парсер скрипт сервер кластер контейнер докер микросервис рефакторинг дебаг линтер компилятор
библиотека датасет эмбеддинг трансформер биткоин блокчейн криптовалюта криптобиржа майнинг
стартап инвестор питч лендинг таргет таргетолог копирайтер копирайтинг смм сеошник
гуглить загуглить погуглить коммитить закоммитить деплоить задеплоить пушить запушить мерджить
смерджить дебажить отдебажить логиниться залогиниться разлогиниться лайкать лайкнуть репостить
репостнуть скринить заскринить хостить апгрейдить обновить забанить разбанить зафрендить чатиться
автокоррекция автозамена автозаполнение раскладка сабреддит телега телеграм ватсап ютуб инстаграм
доставка самокат электросамокат электромобиль зарядка беспилотник дрон квадрокоптер
""".split()
EN_NEW = """
repo repos commit commits codebase backend frontend devops kubernetes docker github gitlab
chatbot chatbots chatgpt llm llms prompt prompts tokenizer dataset datasets webhook webhooks
changelog hotfix refactor refactoring linter middleware typescript javascript
emoji emojis selfie selfies podcast podcasts livestream vlog vlogger tiktok reels
crypto bitcoin blockchain ethereum fintech startup startups coworking wifi smartwatch
""".split()
# Forms nobody types: short comparatives with "по-", participles and the like come only
# from the sources themselves.
RU_CLASSES = {"NOUN", "ADJF", "INFN", "VERB"}


def drop_rare_typos(new, unknown, common, alphabet):
    """An unknown word goes when a known neighbour is far more common."""
    return {w: c for w, c in new.items() if w not in unknown
            or not any(common.get(n, 0) > 30 * c for n in neighbours(w, alphabet))}


def extend(words, language, pattern, is_known, alphabet, banned=frozenset()):
    total = sum(words.values())
    new = {}
    unknown = set()
    for word, share in wordfreq.get_frequency_dict(language, "large").items():
        if word in words or word in banned or share < RARE[language] or len(word) < 3 or len(word) > 24 or not pattern.match(word):
            continue
        new[word] = max(1, round(share * total))
        if share < UNKNOWN:
            unknown.add(word)
    known = is_known(unknown)
    new = {w: c for w, c in new.items() if w not in unknown or w in known}
    doubtful = set(new) - is_known(set(new))
    return drop_rare_typos(new, doubtful, words, alphabet)


def russian(words):
    morph = pymorphy3.MorphAnalyzer()
    new = extend(words, "ru", RU, lambda ws: {w for w in ws if morph.word_is_known(w)}, RU_ALPHABET)
    print("ru from sources", len(new))
    have = words.keys() | new.keys()

    def forms(word):
        if word.endswith("ить"):  # pymorphy3 takes new verbs such as "гуглить" for the "бить" kind
            return {word[:-3] + end for end in "ить ит ят им ишь ите и ил ила ило или".split()}
        best = morph.parse(word)[0]
        if best.tag.POS not in RU_CLASSES:
            return set()
        return {f.word for f in best.lexeme if f.tag.POS in ("NOUN", "ADJF", "INFN", "VERB")
                and not {"Arch", "Erro", "Dist", "Slng"} & set(map(str, f.tag.grammemes)) and RU.match(f.word)}

    added = {}
    # The other cases of nouns that are in use, for example "репозиториев".
    for word, count in list(new.items()) + list(words.items()):
        if count < COMMON_NOUN:
            continue
        best = morph.parse(word)[0]
        if best.tag.POS == "NOUN" and best.is_known and best.normal_form == word \
                and not {"Name", "Surn", "Patr"} & set(map(str, best.tag.grammemes)):
            for form in forms(word) - have:
                added[form] = max(added.get(form, 0), min(count // 10, 5))
    print("ru noun cases", len(added))
    for word in RU_NEW:
        for form in forms(word) | {word}:
            if form not in words:
                new[form] = max(new.get(form, 0), 60 if form == word else 25)
    return {**added, **new, **words}


def english(words):
    def known(ws):
        return ws - misspelled(sorted(ws), "en_US")
    new = extend(words, "en", EN, known, EN_ALPHABET, EN_FRAGMENTS | EN_BARE)
    print("en from sources", len(new))
    for word in EN_NEW:
        new[word] = max(new.get(word, 0), 100)
    return {**new, **words}


def main():
    folder = Path(sys.argv[1])
    for name, build in (("ru", russian), ("en", english)):
        path = folder / f"{name}.txt"
        words = build(dict(load(path)))
        ranked = sorted(words.items(), key=lambda kv: (-kv[1], kv[0]))
        path.write_text("".join(f"{w} {c}\n" for w, c in ranked), encoding="utf-8")
        print(name, len(ranked), path.stat().st_size)


if __name__ == "__main__":
    main()
