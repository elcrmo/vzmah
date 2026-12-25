import SwiftUI

@main
struct RefleksyApp: App {
    var body: some Scene {
        WindowGroup { GuideView() }
    }
}

struct GuideView: View {
    private let gestures = [
        ("arrow.right", "Вправо", "пробел и исправление слова, ещё раз: точка"),
        ("arrow.left", "Влево", "стереть слово, удерживать: стирать дальше"),
        ("arrow.down", "Вниз", "следующий вариант слова или знака"),
        ("arrow.up", "Вверх", "предыдущий вариант; на своём слове: запомнить его"),
        ("shift", "На shift", "вправо: символы, вверх: язык, вниз: другая клавиатура, удержать: автокоррекция"),
        ("delete.left", "На backspace", "влево: эмодзи, вверх: новая строка, вниз: скрыть клавиатуру"),
        ("bookmark", "Удержать backspace", "ярлыки: свой текст по свайпу вниз на выбранной клавише"),
        ("rectangle.topthird.inset.filled", "Два пальца вверх или вниз", "показать или скрыть панель; по ней влево и вправо: действия и цифры"),
        ("plus", "Плюс на панели", "своя кнопка: сначала напиши текст, например email, потом нажми плюс"),
        ("arrow.up.left.and.arrow.down.right", "Удержать и вести", "двигать курсор"),
        ("repeat", "Вверх с удержанием", "печатать букву подряд"),
        ("arrow.left.and.right", "По пробелу", "русский или английский"),
        ("hand.tap", "Удержать е, ь или верхний ряд", "ё, ъ и цифры 1–0"),
        ("gearshape", "Удержать 123", "настройки; если строка с пробелом скрыта, они на экране символов"),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section("Попробовать здесь") {
                    TryField().frame(height: 90)
                }
                Section("Включить на всём iPhone") {
                    Text("Настройки → Основные → Клавиатура → Клавиатуры → Новые клавиатуры → Refleksy")
                    Text("В любом поле нажми на глобус и выбери «Refleksy».")
                    Text("Полный доступ нужен только кнопкам «Копировать», «Вырезать» и «Вставить». Refleksy ничего не отправляет в интернет.")
                    Button("Открыть настройки") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section("Свайпы") {
                    ForEach(gestures, id: \.1) { gesture in
                        Label {
                            VStack(alignment: .leading) {
                                Text(gesture.1).bold()
                                Text(gesture.2).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: gesture.0) }
                    }
                }
            }
            .navigationTitle("Refleksy")
        }
    }
}
