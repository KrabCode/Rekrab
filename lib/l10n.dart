/// The name of each language in itself, in the order they are offered.
enum Language {
  en('English'),
  cs('Čeština'),
  uk('Українська');

  const Language(this.label);
  final String label;
}

/// What the app is shown in.
Language language = Language.en;

/// [english] in the current language, with each {} filled from [values].
/// Poker terms stay English in every language.
String t(String english, [List<Object> values = const []]) {
  final other = words[english];
  var text = switch (language) {
    Language.en => english,
    Language.cs => other?.$1 ?? english,
    Language.uk => other?.$2 ?? english,
  };
  for (final value in values) {
    text = text.replaceFirst('{}', '$value');
  }
  return text;
}

/// English to Czech and Ukrainian.
const words = <String, (String, String)>{
  // Lobby
  'Refill chips': ('Doplnit žetony', 'Поповнити фішки'),
  'Back to {}': ('Zpátky na {}', 'Назад до {}'),
  'Review': ('Rozbor', 'Розбір'),
  'Settings': ('Nastavení', 'Налаштування'),
  'Stats': ('Statistiky', 'Статистика'),

  // Patch notes
  'New in {}': ('Novinky ve verzi {}', 'Нове у версії {}'),
  'The coach is right more often on the turn and the river, most of all on Accurate.': (
    'Kouč se častěji trefuje na turnu a riveru, nejvíc na přesný úrovni.',
    'Тренер частіше має рацію на turn і river, найбільше на точному рівні.'
  ),
  'Opponents work out the river properly, so they no longer fold very strong hands there.': (
    'Soupeři si river pořádně spočítaj, takže tam už nezahazujou hodně silný ruce.',
    'Суперники як слід прораховують river і вже не скидають там дуже сильні руки.'
  ),
  'Click a grade or its values to keep them up. The table waits until you click somewhere else.': (
    'Klikni na hodnocení nebo jeho čísla a zůstanou na stole. Hra počká, dokud neklikneš jinam.',
    'Натисни на оцінку або її числа, і вони залишаться. Гра зачекає, доки не натиснеш деінде.'
  ),
  'The coach is right a little more often on the turn with several Regs, on Medium and Accurate.': (
    'Kouč se o něco častěji trefuje na turnu s víc Regama, na střední a přesný úrovni.',
    'Тренер трохи частіше має рацію на turn з кількома Reg, на середньому й точному рівнях.'
  ),
  'The trophy opens your achievements. Some are for playing well.': (
    'Pohárek otevře tvoje úspěchy. Některý jsou i za dobrou hru.',
    'Кубок відкриває твої досягнення. Деякі навіть за добру гру.'
  ),
  'The stakes are now 5/10, 10/20, 25/50 and 50/100.': (
    'Hraje se teď 5/10, 10/20, 25/50 a 50/100.',
    'Тепер ставки 5/10, 10/20, 25/50 і 50/100.'
  ),
  'The table no longer freezes on some rivers with several players.': (
    'Stůl už nezamrzá na některejch riverech s víc hráči.',
    'Стіл більше не зависає на деяких риверах із кількома гравцями.'
  ),
  'The trophy button is as gray as the settings.': (
    'Tlačítko s pohárkem je šedý jako nastavení.',
    'Кнопка з кубком тепер сіра, як і налаштування.'
  ),
  'The coach can be turned off in the settings.': (
    'Kouče jde v nastavení vypnout.',
    'Тренера можна вимкнути в налаштуваннях.'
  ),
  'The winnings graph counts all your hands, also after a Rekrab.': (
    'Graf výher počítá všechny tvoje handy, i po Rekrabu.',
    'Графік виграшів рахує всі твої роздачі, навіть після Rekrab.'
  ),
  'The buttons in the top right corner line up with the text next to them.': (
    'Tlačítka vpravo nahoře jsou zarovnaný s textem vedle.',
    'Кнопки вгорі праворуч вирівняні з текстом поруч.'
  ),
  'What is new shows up here after an update.': (
    'Po aktualizaci se tu ukážou novinky.',
    'Після оновлення тут з’являтимуться новини.'
  ),

  // Stats
  'Style': ('Styl', 'Стиль'),
  'Raises over calls': ('Raise vs. call', 'Raise чи call'),
  'Aggressive': ('Agresivní', 'Агресивно'),
  'Passive': ('Pasivní', 'Пасивно'),
  'Loose': ('Loose', 'Loose'),
  'Mistakes': ('Chyby', 'Помилки'),
  'Too loose preflop': ('Moc loose preflop', 'Занадто loose preflop'),
  'Bad raise preflop': ('Špatný raise preflop', 'Поганий raise preflop'),
  'Bad call': ('Špatný call', 'Поганий call'),
  'Bad bet': ('Špatný bet', 'Поганий bet'),
  'Wrong size': ('Špatná velikost', 'Не той розмір'),
  'Missed bet': ('Prošvihnutý bet', 'Пропущений bet'),
  'Bad fold': ('Špatný fold', 'Поганий fold'),
  'Missed raise preflop': ('Prošvihnutý raise preflop', 'Пропущений raise preflop'),
  'Too tight preflop': ('Moc tight preflop', 'Занадто tight preflop'),
  'Opponents': ('Soupeři', 'Суперники'),
  'Player types': ('Typy hráčů', 'Типи гравців'),
  'Calls too much and rarely raises. Bet your good hands and skip the bluffs.': (
    'Moc callí a skoro neraisuje. Dobrý ruce betuj a na bluff zapomeň.',
    'Забагато колить і майже не рейзить. Став із гарними руками й забудь про bluff.'
  ),
  'Waits for strong hands. Steal the blinds, but believe the raises.': (
    'Čeká na silný ruce. Krást blindy můžeš, ale raisům věř.',
    'Чекає на сильні руки. Блайнди кради, але його raise вір.'
  ),
  'Tight and aggressive. Solid, but folds a lot to big river bets.': (
    'Tight a agresivní. Hraje dobře, ale na velký bety na riveru často dá fold.',
    'Tight і агресивний. Грає добре, але на великі bet на river часто дає fold.'
  ),
  'Loose and aggressive. Plays and bluffs a lot, so call down lighter.': (
    'Loose a agresivní. Hodně hraje a blufuje, tak ho callni i se slabší rukou.',
    'Loose і агресивний. Багато грає й блефує, тож роби call і зі слабшою рукою.'
  ),
  'Plays close to theory: balanced and hard to bluff.': (
    'Hraje skoro podle teorie: vyváženě, a blufovat ho je těžký.',
    'Грає майже за теорією: збалансовано, і його важко блефувати.'
  ),
  'Out of chips': ('Došly žetony', 'Фішки скінчились'),
  'Sit down at {} with {}': ('Hrát na {} s {}', 'Сісти на {} з {}'),
  'Winnings': ('Výhry', 'Виграш'),
  'Hand {}': ('Handa {}', 'Роздача {}'),

  // Updates
  'Updating to {}': ('Aktualizuju na {}', 'Оновлюю до {}'),
  'Leave the table to update': (
    'Pro aktualizaci odejdi od stolu',
    'Щоб оновити, встань з-за столу'
  ),
  'Update to {}': ('Aktualizovat na {}', 'Оновити до {}'),
  'Update failed, retry': ('Nepovedlo se, zkusit znovu', 'Не вийшло, ще раз'),
  'Check for updates': ('Zkontrolovat aktualizace', 'Перевірити оновлення'),
  'Checking': ('Kontroluju', 'Перевіряю'),
  'Up to date': ('Máš nejnovější', 'Маєш останню'),
  'Check failed, retry': ('Nepovedlo se, zkusit znovu', 'Не вийшло, ще раз'),

  // Achievements
  'Achievements': ('Úspěchy', 'Досягнення'),
  'Reached {} chips': ('{} žetonů na kontě', '{} фішок на рахунку'),
  'Bluffed a Station': ('Vyblafovat Station', 'Блеф проти Station вдався'),
  'Caught a LAG bluffing': ('Nachytat LAGa při blafu', 'Спіймати LAG на блефі'),
  'Paid off a Nit': ('Zaplatit Nitovi', 'Заплатити Nit'),
  'Won 500 chips with a blunder': (
    'Vyhrát 500 žetonů s blunderem',
    'Виграти 500 фішок з blunder'
  ),
  'Won with only mistakes': ('Vyhrát jen se samejma chybama', 'Виграти на самих помилках'),
  'Made three blunders in one hand': (
    'Tři blundery v jedný handě',
    'Три blunder за одну роздачу'
  ),
  'Lost 1000 chips on a good idea': (
    'Prohrát 1000 žetonů na dobrým nápadu',
    'Програти 1000 фішок на добрій ідеї'
  ),
  'Lost 5000 chips on a good idea': (
    'Prohrát 5000 žetonů na dobrým nápadu',
    'Програти 5000 фішок на добрій ідеї'
  ),
  'Won with 72': ('Vyhrát se 72', 'Виграти з 72'),
  'Won with 32': ('Vyhrát s 32', 'Виграти з 32'),
  'Cracked aces': ('Porazit esa', 'Перемогти тузи'),
  'Lost with aces': ('Prohrát s esama', 'Програти з тузами'),
  'Folded aces before the flop': (
    'Zahodit esa před flopem',
    'Скинути тузи до флопу'
  ),
  'Raised aces and everyone folded': (
    'Raisnout esa a všichni složí',
    'Підняти з тузами, і всі скинули'
  ),
  'Lost with a full house': ('Prohrát s full housem', 'Програти з фул-хаусом'),
  'Won with four of a kind': ('Vyhrát s pokerem', 'Виграти з каре'),
  'Won with a straight flush': (
    'Vyhrát se straight flushem',
    'Виграти зі стріт-флешем'
  ),
  'Lost everything': ('Prohrát všechno', 'Програти все'),

  // Settings
  'Back': ('Zpět', 'Назад'),
  'Name': ('Jméno', "Ім'я"),
  'Master volume': ('Hlasitost', 'Гучність'),
  'Play': ('Hra', 'Гра'),
  'May improve the sound of headphones that fall asleep, at the cost of battery. (Krab has a charger if you need one)': (
    'Může zlepšit zvuk sluchátek, který usínají, ale žere baterku. (Krab má kdyžtak nabíječku)',
    'Може покращити звук навушників, що засинають, але їсть батарею. (Якщо що, Краб має зарядку)'
  ),
  'Keep Bluetooth awake': ('Neuspávat Bluetooth', 'Не присипляти Bluetooth'),
  'Coach': ('Kouč', 'Тренер'),
  'Off': ('Vypnutej', 'Вимкнено'),
  'Fast': ('Rychlej', 'Швидкий'),
  'Medium': ('Střední', 'Середній'),
  'Accurate': ('Přesnej', 'Точний'),
  'How long the coach thinks about your moves after the flop. Slower levels are right more often.\n\nAgainst one Reg, it checks your move against what it learned from a poker solver. Fast gives the same grade as the solver 81% of the time, Medium 85% and Accurate 86%. With several Regs in the pot it is about 75% on every level.\n\nAgainst other types, it tries out every option many times to see which one earns the most against them. Slower levels try more often, so luck matters less. On the river against one opponent it calculates every option instead.\n\nBefore the flop, the level hardly matters.': (
    'Jak dlouho kouč přemejšlí o tvejch tazích po flopu. Pomalejší úrovně se trefujou častěji.\n\nProti jednomu Regovi porovnává tvůj tah s tím, co se naučil od pokerovýho solveru. Rychlej dá stejný hodnocení jako solver v 81 % případů, střední v 85 % a přesnej v 86 %. S víc Regama v potu je to na všech úrovních kolem 75 %.\n\nProti ostatním typům zkouší každou možnost mnohokrát a hledá, která proti nim vydělá nejvíc. Pomalejší úrovně zkoušejí víckrát, takže tolik nezáleží na štěstí. Na riveru proti jednomu soupeři místo toho všechny možnosti spočítá.\n\nPřed flopem na úrovni skoro nezáleží.',
    'Скільки тренер думає над твоїми ходами після flop. Повільніші рівні частіше мають рацію.\n\nПроти одного Reg він порівнює твій хід із тим, чого навчився від покерного солвера. Швидкий дає ту саму оцінку, що й солвер, у 81 % випадків, середній у 85 %, точний у 86 %. Коли в банку кілька Reg, усі рівні вгадують близько 75 %.\n\nПроти інших типів він багато разів пробує кожен варіант і шукає, який заробляє проти них найбільше. Повільніші рівні пробують частіше, тож удача важить менше. На river проти одного суперника він натомість прораховує всі варіанти.\n\nДо flop рівень майже не має значення.',
  ),
  'Game speed': ('Rychlost hry', 'Швидкість гри'),
  'Result pause': ('Pauza na výsledek', 'Пауза на результат'),
  'Opponent types': ('Typy soupeřů', 'Типи суперників'),
  'Grade as I play': ('Hodnotit během hry', 'Оцінювати по ходу гри'),
  'Deal next hand automatically': (
    'Rozdat další ruku automaticky',
    'Роздавати далі автоматично'
  ),
  'Skip hands folded preflop': (
    'Po foldu preflop přeskočit zbytek',
    'Після fold на preflop пропускати решту'
  ),
  'Refill to 1000 automatically': (
    'Automaticky doplnit na 1000',
    'Автоматично поповнювати до 1000'
  ),
  'Window': ('Okno', 'Вікно'),
  'Always on top': ('Vždycky navrchu', 'Завжди зверху'),
  'Opacity': ('Krytí', 'Непрозорість'),
  'Updates': ('Aktualizace', 'Оновлення'),
  'Update automatically': ('Aktualizovat automaticky', 'Оновлювати автоматично'),
  'Version {}': ('Verze {}', 'Версія {}'),
  'Clear data': ('Smazat data', 'Стерти дані'),
  'Clear data?': ('Smazat data?', 'Стерти дані?'),
  'Bankroll, winnings and all hands. This cannot be undone.': (
    'Bankroll, výhry a všechny handy. Nejde to vrátit.',
    'Bankroll, виграші й усі роздачі. Назад не повернеш.'
  ),
  'Cancel': ('Zrušit', 'Скасувати'),

  // Table
  'Hero': ('Hrdina', 'Герой'),
  'Leave table': ('Odejít od stolu', 'Встати з-за столу'),
  'Review hands': ('Rozbor hand', 'Розбір роздач'),
  'Leave during this hand?': ('Odejít uprostřed handy?', 'Піти посеред роздачі?'),
  'You give up the {} you have in the pot.': (
    'Přijdeš o {}, co máš v potu.',
    'Втратиш {}, які вже в pot.'
  ),
  'Keep playing': ('Hrát dál', 'Грати далі'),
  '{} wins {}': ('{} bere {}', '{} забирає {}'),
  '{} with {}': ('{}, {}', '{}, {}'),
  ', {} folds': (', {} fold', ', {} fold'),
  '{} win a share': ('Split pot: {}', 'Split pot: {}'),
  '{} split with {}': ('Split pot: {}, {}', 'Split pot: {}, {}'),
  '{} split, the board has {}': (
    'Split pot: {}, na boardu je {}',
    'Split pot: {}, на борді {}'
  ),
  ' and ': (' a ', ' і '),
  'is thinking': ('přemýšlí', 'думає'),
  'Grading': ('Hodnotím', 'Оцінюю'),
  'After this hand (undo)': (
    'Po týhle handě (zrušit)',
    'Після цієї роздачі (назад)'
  ),
  '{} after this hand': ('{} po týhle handě', '{} після роздачі'),
  'Up to {}': ('Do {}', 'До {}'),
  'Deal next hand ({})': ('Další handa ({})', 'Далі ({})'),
  'Skip to the end ({})': ('Přeskočit ({})', 'Пропустити ({})'),
  'Space': ('mezerník', 'пробіл'),

  // Keys
  'Keys': ('Klávesy', 'Клавіші'),
  'Press a key': ('Zmáčkni klávesu', 'Натисни клавішу'),
  'Reset': ('Výchozí', 'Скинути'),
  'Done': ('Hotovo', 'Готово'),
  'Deal / Skip': ('Rozdat / Přeskočit', 'Роздати / Пропустити'),
  'Zoom': ('Zoom', 'Масштаб'),
  'Scroll': ('kolečko', 'коліщатко'),
  'Zoom in': ('Přiblížit', 'Збільшити'),
  'Zoom out': ('Oddálit', 'Зменшити'),
  'Reset zoom': ('Původní velikost', 'Звичайний розмір'),
  'Install': ('Nainstalovat', 'Встановити'),
  'Full screen': ('Celá obrazovka', 'На весь екран'),
  'undo': ('zrušit', 'назад'),
  'Raise to {}': ('Raise na {}', 'Raise до {}'),
  'One big blind less': ('O big blind míň', 'На big blind менше'),
  'One big blind more': ('O big blind víc', 'На big blind більше'),

  // Review
  'Good': ('Dobře', 'Добре'),
  'Close': ('Těsně', 'Майже'),
  'Mistake': ('Chyba', 'Помилка'),
  'Blunder': ('Hrubka', 'Ляп'),
  '{}. Better: {}': ('{}. Lepší: {}', '{}. Краще: {}'),
  '{} (better: {})': ('{} (lepší: {})', '{} (краще: {})'),
  'Mistakes only': ('Jen chyby', 'Лише помилки'),
  'Big hands only': ('Jen velký handy', 'Лише великі роздачі'),
  'No hands': ('Žádný handy', 'Роздач нема'),
  'No mistakes': ('Žádný chyby', 'Помилок нема'),
  'No decision': ('Bez rozhodnutí', 'Без рішень'),
  'No decisions': ('Bez rozhodnutí', 'Без рішень'),
  'No hand selected': ('Není vybraná handa', 'Роздачу не вибрано'),
  'Most mistakes: {}, {} of {}': (
    'Nejvíc chyb: {}, {} z {}',
    'Найбільше помилок: {}, {} з {}'
  ),
  '{} to call': ('Call za {}', 'Call за {}'),
  'EV in chips': ('EV v žetonech', 'EV у фішках'),
};

/// One, a few (2 to 4) or many, the way Czech and Ukrainian count.
T _plural<T>(int n, T one, T few, T many) {
  if (language == Language.uk) {
    final tens = n % 100;
    if (tens > 10 && tens < 15) return many;
    n %= 10;
  }
  return n == 1 ? one : (n > 1 && n < 5 ? few : many);
}

String handCount(int n) => switch (language) {
      Language.en => n == 1 ? '1 hand' : '$n hands',
      Language.cs => '$n ${_plural(n, 'handa', 'handy', 'hand')}',
      Language.uk => '$n ${_plural(n, 'роздача', 'роздачі', 'роздач')}',
    };

/// Like "+18 in 3 hands".
String netIn(String net, int hands) => switch (language) {
      Language.en => '$net in ${handCount(hands)}',
      Language.cs => '$net za $hands ${_plural(hands, 'handu', 'handy', 'hand')}',
      Language.uk =>
        '$net за $hands ${_plural(hands, 'роздачу', 'роздачі', 'роздач')}',
    };

String decisionCount(int decisions, int hands) => switch (language) {
      Language.en => '$decisions decisions in ${handCount(hands)}',
      Language.cs => '$decisions rozhodnutí, ${handCount(hands)}',
      Language.uk => '$decisions '
          '${_plural(decisions, 'рішення', 'рішення', 'рішень')}, '
          '${handCount(hands)}',
    };

// ---- Text that is saved with a hand ----
//
// The coach, the engine and the saved hands only know English. It is
// translated when shown, so old hands follow the language too. Anything not
// recognised, such as a note from an older version, stays as it is.

typedef _Rule = (RegExp, String Function(Match m) cs, String Function(Match m) uk);

String? _apply(List<_Rule> rules, String text) {
  for (final (pattern, cs, uk) in rules) {
    final m = pattern.firstMatch(text);
    if (m != null) return language == Language.cs ? cs(m) : uk(m);
  }
  return null;
}

/// Like "Raise to 15".
String actionText(String label) {
  final to = RegExp(r'^Raise to (\d+)$').firstMatch(label)?[1];
  return to == null ? label : t('Raise to {}', [to]);
}

const _ranks = {
  'deuce': '2', 'three': '3', 'four': '4', 'five': '5', 'six': '6', //
  'seven': '7', 'eight': '8', 'nine': '9', 'ten': '10', 'jack': 'J',
  'queen': 'Q', 'king': 'K', 'ace': 'A',
};

String _rank(String word) =>
    _ranks[word] ?? _ranks[word.replaceFirst(RegExp(r'e?s$'), '')] ??
    _ranks[word.replaceFirst(RegExp(r's$'), '')] ?? word;

final _made = <_Rule>[
  (RegExp(r'^a (royal flush)$'), (m) => m[1]!, (m) => m[1]!),
  (
    RegExp(r'^a (straight flush|flush|straight), (\w+) high$'),
    (m) => '${m[1]}, ${_rank(m[2]!)} high',
    (m) => '${m[1]}, ${_rank(m[2]!)} high'
  ),
  (
    RegExp(r'^four (\w+)$'),
    (m) => 'quads ${_rank(m[1]!)}',
    (m) => 'quads ${_rank(m[1]!)}'
  ),
  (
    RegExp(r'^three (\w+)$'),
    (m) => 'trips ${_rank(m[1]!)}',
    (m) => 'trips ${_rank(m[1]!)}'
  ),
  (
    RegExp(r'^a (full house), (\w+) over (\w+)$'),
    (m) => '${m[1]}, ${_rank(m[2]!)} a ${_rank(m[3]!)}',
    (m) => '${m[1]}, ${_rank(m[2]!)} і ${_rank(m[3]!)}'
  ),
  (
    RegExp(r'^(two pair), (\w+) and (\w+)$'),
    (m) => '${m[1]}, ${_rank(m[2]!)} a ${_rank(m[3]!)}',
    (m) => '${m[1]}, ${_rank(m[2]!)} і ${_rank(m[3]!)}'
  ),
  (
    RegExp(r'^a pair of (\w+)$'),
    (m) => 'pár ${_rank(m[1]!)}',
    (m) => 'пара ${_rank(m[1]!)}'
  ),
  (
    RegExp(r'^(\w+) high$'),
    (m) => '${_rank(m[1]!)} high',
    (m) => '${_rank(m[1]!)} high'
  ),
];

/// Like "two pair, sixes and fives".
String madeHandText(String text) =>
    language == Language.en ? text : _apply(_made, text) ?? text;

final _log = <_Rule>[
  (
    RegExp(r'^posts? (.*)$'),
    (m) => 'blind ${m[1]}',
    (m) => 'blind ${m[1]}'
  ),
  (
    RegExp(r'^raises? to (.*)$'),
    (m) => 'raise na ${m[1]}',
    (m) => 'raise до ${m[1]}'
  ),
  (
    RegExp(r'^(fold|check|call|bet)s?( .*)?$'),
    (m) => '${m[1]}${m[2] ?? ''}',
    (m) => '${m[1]}${m[2] ?? ''}'
  ),
  (RegExp(r'^wins (.*)$'), (m) => 'bere ${m[1]}', (m) => 'забирає ${m[1]}'),
  (
    RegExp(r'^shows ([^,]*), (.*)$'),
    (m) => 'ukazuje ${m[1]}, ${madeHandText(m[2]!)}',
    (m) => 'показує ${m[1]}, ${madeHandText(m[2]!)}'
  ),
  (
    RegExp(r'^left the table$'),
    (_) => 'odchází od stolu',
    (_) => 'встає з-за столу'
  ),
];

/// What a player did, without the name, like "raises to 15".
String logText(String text) {
  // Hands saved before 1.0.31 have "raise" for the hero.
  final third = text.replaceFirstMapped(
      RegExp(r'^(post|fold|check|call|bet|raise|show|win)\b'),
      (m) => '${m[1]}s');
  return language == Language.en ? third : _apply(_log, third) ?? third;
}

final _reasons = <_Rule>[
  (
    RegExp(r'^(\w+) from (\w+) is an? (\w+)(.*)\.$'),
    (m) => '${m[1]} z ${m[2]} je ${m[3]}${_situation(m[4]!)}.',
    (m) => '${m[1]} з ${m[2]} — це ${m[3]}${_situation(m[4]!)}.'
  ),
  (
    RegExp(r'^Far too big, around (\d+) is enough\.$'),
    (m) => 'Hrozně moc, stačí tak ${m[1]}.',
    (m) => 'Аж надто багато, вистачить десь ${m[1]}.'
  ),
  (
    RegExp(r'^A bit big, around (\d+) is enough\.$'),
    (m) => 'Trochu moc, stačí tak ${m[1]}.',
    (m) => 'Трохи забагато, вистачить десь ${m[1]}.'
  ),
  (
    RegExp(r'^(\d+%) equity, (\d+%) needed to call\.$'),
    (m) => '${m[1]} equity, na call potřebuješ ${m[2]}.',
    (m) => '${m[1]} equity, для call треба ${m[2]}.'
  ),
  (
    RegExp(r'^Good bluff: (\d+%) folds, (\d+%) needed\.$'),
    (m) => 'Dobrej bluff: fold v ${m[1]}, stačí ${m[2]}.',
    (m) => 'Гарний bluff: fold у ${m[1]}, вистачить ${m[2]}.'
  ),
  (
    RegExp(r'^Bluff: (\d+%) folds, (\d+%) needed\.$'),
    (m) => 'Bluff: fold v ${m[1]}, potřebuješ ${m[2]}.',
    (m) => 'Bluff: fold у ${m[1]}, треба ${m[2]}.'
  ),
];

const _advice = <String, (String, String)>{
  'A smaller bluff risks less.': (
    'Menší bluff tě vyjde levněji.',
    'Менший bluff коштує дешевше.'
  ),
  'Stations call too much.': (
    'Station moc často dává call.',
    'Station занадто часто робить call.'
  ),
  'Nits fold too much.': (
    'Nit moc často dává fold.',
    'Nit занадто часто робить fold.'
  ),
  'Nits rarely bluff.': (
    'Nit skoro nikdy nebluffuje.',
    'Nit майже ніколи не блефує.'
  ),
  'LAGs bluff a lot.': ('LAG hodně bluffuje.', 'LAG багато блефує.'),
  'Checking is free.': ('Check je zadarmo.', 'Check нічого не коштує.'),
  'The price was good.': ('Cena byla dobrá.', 'Ціна була хороша.'),
  'Later bets make up for the price.': (
    'Další sázky to vynahradí.',
    'Наступні ставки це окуплять.'
  ),
  'The price was too high.': ('Bylo to moc drahý.', 'Було задорого.'),
  'Later bets cost more than you win.': (
    'Další sázky tě vyjdou dráž, než kolik vyhraješ.',
    'Наступні ставки обійдуться дорожче, ніж виграєш.'
  ),
  "Villain's later bets cost more than a call wins.": (
    'Další bety soupeře tě vyjdou dráž, než kolik call vyhraje.',
    'Наступні bet суперника обійдуться дорожче, ніж виграє call.'
  ),
  "Villain's later bets cost more than you win.": (
    'Další bety soupeře tě vyjdou dráž, než kolik vyhraješ.',
    'Наступні bet суперника обійдуться дорожче, ніж виграєш.'
  ),
  // In hands saved before 1.0.26.
  'Raise for value.': ('Raise pro value.', 'Raise на value.'),
  'Bet for value.': ('Bet pro value.', 'Bet на value.'),
  'Betting gets enough folds.': (
    'Na bet bude dost foldů.',
    'На bet буде досить fold.'
  ),
  'Raising gets enough folds.': (
    'Na raise bude dost foldů.',
    'На raise буде досить fold.'
  ),
  'Smaller keeps worse hands in.': (
    'Menší nechá ve hře i horší ruce.',
    'Менша ставка лишить у грі слабші руки.'
  ),
  'Bigger earns more.': ('Větší vydělá víc.', 'Більша принесе більше.'),
  'Worse hands fold, better ones call.': (
    'Horší ruce daj fold, lepší call.',
    'Слабші руки дадуть fold, сильніші — call.'
  ),
  'Dry board, bet small.': (
    'Suchej board, betuj málo.',
    'Сухий board, став мало.'
  ),
  'Wet board, bet big.': (
    'Mokrej board, betuj hodně.',
    'Мокрий board, став багато.'
  ),
  'This board suits the raiser.': (
    'Tenhle board sedí raiserovi.',
    'Цей board пасує рейзеру.'
  ),
  'This board suits the caller.': (
    'Tenhle board sedí callerovi.',
    'Цей board пасує колеру.'
  ),
  'Not enough folds for a bluff.': (
    'Na bluff je málo foldů.',
    'Для bluff замало fold.'
  ),
};

String _situation(String text) {
  if (text == ' over limpers') {
    return language == Language.cs ? ' po limpu' : ' після limp';
  }
  final m = RegExp(r'^ facing a (tight |loose )?(?:([A-Z]+) )?(re-)?raise$')
      .firstMatch(text);
  if (m == null) return text;
  final (against, from) =
      language == Language.cs ? (' proti ', ' z ') : (' проти ', ' з ');
  return '$against${m[1] ?? ''}${m[3] ?? ''}raise'
      '${m[2] == null ? '' : '$from${m[2]}'}';
}

/// The coach's note, sentence by sentence.
String reasonText(String text) {
  if (language == Language.en) return text;
  return [
    for (final s in text.split(RegExp(r'(?<=\.) ')))
      switch (_advice[s]) {
        final known? => language == Language.cs ? known.$1 : known.$2,
        null => _apply(_reasons, s) ?? s,
      }
  ].join(' ');
}
