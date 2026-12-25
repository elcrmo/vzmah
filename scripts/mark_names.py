#!/usr/bin/env python3
"""Mark the words that are written with capitals. Run last, after extend_dictionaries.py.

usage: mark_names.py DICTIONARIES_DIR AMERICAN_ENGLISH
Needs pymorphy3 and pymorphy3-dicts-ru (pip). AMERICAN_ENGLISH is the word list of
Debian's "wamerican" package (SCOWL), which writes names with capitals.

A letter after the count says how to write the word:
  C  always with a capital: "джон 5000C"
  A  all capitals: "сша 4000A"
  E  either way, for example "роза": the capital is offered, not chosen
"""
import re
import sys
from pathlib import Path

import pymorphy3

NAME = {"Name", "Surn", "Patr", "Geox"}
# Only names for the dictionary of forms, but everyday words or fragments in messages.
RU_PLAIN = set("""
ато упа акад анти изи хани аст ата краш краша авиа рип тош пра лол фаст лайн фета веги буга анд
мана мане амн реж дир зор дил куки рики кака соб эко бобо эмм ун набу нива ниву ниве
ровно мило геи гей пита ферма вели жук победа дели гори колу кола грозного поли поля
""".split())
# Have another meaning, but are nearly always names.
RU_CAPITAL = set("""
киев генри бен ленина билли боб сочи карл алан картер иванов франции ростов мари оскара эрика
спенсер лавров гордон лора карла марк германии лори баку навального эли лана путину путин путина
калифорнии виктория попов глория колин рене курт соня али морозов индии максима ангела гари попова
макса макс ленину франклин калифорния риге хант вероника соловьев иваново петрова дина франция лена
берлин кларка бостон бах чайковского филадельфии новиков антонов бостоне дима рига берлине трамп катя
калифорнию линкольна белов маргарита изабелла невского виноградов марса карпов камчатки камчатке риги
германию власов ильин максимов мельников орлеан трампа жуковского титов виктории марком гончаров мадлен
картера рома дзержинского жуковский островский грета кинга симонов индию индия долли панов наполеон
гордона максим эрику антонова калуга орлеане куликов мартынов куба калуге валя коля лены юра юры юре
юрой кати катю кате паша маша маши маше люба любе любу люда люду люды сони соню соне роме жени женя
тоня димы диму диме толя толе костя валера берлина юпитер уран голубев чайковский сахаров серафима
дзержинский ломоносов чехов камчатка катар катаре крюков репина симонова наполеона дамаск дамаске
ангары ньютона саше ригу белинского румянцев сокольники сидней коновалов филадельфию аркадий
филадельфия беляков максиму наполеоном спенсера каннах хмельницкого максвелл иркутском серафим варвары
пастернака рому лоре лену маргариту лайма ивановым иванову останкино фомина юрьева кержаков викторию
лениным лужков воронова кабуле сергиев кюри зубков ивановой лавровым марселе лене осип волгой волге
волга волги волгу сердюков суслов петров маргариты никольского винница виннице вероники веронике вероникой
варя варю варе булатов карасев уве оскаром викторией марьино навальным ангаре мишин владимир дмитрий
юля юлю юле юлей даня насте сева сеня сене ксюша алена аленка лида лиды лиде рената ренат
иванова королев королёв путиным францию германия марсель марина оскар фил кузнецов
соколов новиков
""".split())
RU_ABBREVIATIONS = set("""
фбр сша кпсс мвд цска цру рсфср фрг кнр снг мчс уефа мтс мгу нхл аэс кндр риа нтв ооо кпрф юар втб
мкс гэс мвф ржд оон вднх нквд оаэ рбк лдпр гаи лгу влксм ввс кгб мгимо фсин нато увд омон вшэ ссср
птс пту вгтрк мид фмс фнс фсб мхат нии мгту магатэ днр лнр нло днк рнк овд мвб нба фифа
сми жкх внж рвп ндс ндфл инн снилс егэ огэ пдд дтп тв вич
""".split())
# Everyday words that are also names people type: the capital is one swipe away.
RU_EITHER = set("""
света свете свету вера вере веру веры надежда надежды надежде любовь лев льва слава славы славе роза розы розе розу
полина лиля майя тоню толю колю коли машу пашу женю жене саня сани сане лёня леня стеша марс марсе земля
глаша артем ника нику юна злата мила милы милу яна невский орёл орел ходжа
""".split())

EN_SHORT = {"mr", "dr", "tv", "uk", "eu", "cd", "dj", "jo"}
EN_PLAIN = set("ok hon del les las los der van von sep http url jun jul ins ste mac sol das".split())
EN_CAPITAL = set("""
john tom harry jimmy tony bobby bob billy japan china french peter paris maria matt nick josh brad ken sally
august victor lee terry rick smith roger martin sam jerry google
""".split())
EN_EITHER = set("""
god jack bill mark rob dean sue hank robin drew miller randy pat gene jay holly will may march grace
faith hope rose joy amber ruby frank grant chase lord earth sun turkey polish miles max art ray dick lily
daisy violet jasmine crystal dawn eve iris ivy pearl penny victoria apple amazon windows word
""".split())


def russian(words):
    morph = pymorphy3.MorphAnalyzer()
    for word in words:
        if word in RU_ABBREVIATIONS:
            yield word, "A"
        elif word in RU_CAPITAL:
            yield word, "C"
        elif word in RU_EITHER:
            yield word, "E"
        elif word not in RU_PLAIN and len(word) > 2:
            parses = [p for p in morph.parse(word) if p.is_known]
            named = [p for p in parses if NAME & set(map(str, p.tag.grammemes)) and p.tag.POS == "NOUN"]
            if parses and len(named) == len(parses):
                yield word, "C"
            elif named and sum(p.score for p in named) >= 0.6 * sum(p.score for p in parses):
                yield word, "E"


def english(words, source):
    spellings = Path(source).read_text(encoding="utf-8").split()
    small = {w for w in spellings if w[0].islower()}
    large = {w.lower(): w for w in spellings if w[0].isupper()}
    for word in words:
        spelling = large.get(word, "")
        if word in EN_CAPITAL:
            yield word, "C"
        elif word in EN_EITHER:
            yield word, "E"
        elif word in small or word in EN_PLAIN or not spelling or len(word) < 3 and word not in EN_SHORT:
            continue
        elif spelling == word.capitalize():
            yield word, "C"
        elif spelling == word.upper():
            yield word, "A"


def main():
    folder = Path(sys.argv[1])
    for name, marks in (("ru", russian), ("en", lambda words: english(words, sys.argv[2]))):
        path = folder / f"{name}.txt"
        counts = dict(re.fullmatch(r"(\S+) (\d+)[ACE]?", line).groups()
                      for line in path.read_text(encoding="utf-8").splitlines())
        letters = dict(marks(counts))
        path.write_text("".join(f"{w} {c}{letters.get(w, '')}\n" for w, c in counts.items()), encoding="utf-8")
        print(name, {letter: sum(v == letter for v in letters.values()) for letter in "ACE"})


if __name__ == "__main__":
    main()
