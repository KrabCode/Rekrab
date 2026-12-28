/// Cards are ints 0..51: rank * 4 + suit, where rank 0 is a deuce and 12 an ace.
const rankChars = '23456789TJQKA';
const suitChars = 'shdc';

int rankOf(int card) => card >> 2;
int suitOf(int card) => card & 3;

int parseCard(String s) =>
    rankChars.indexOf(s[0]) * 4 + suitChars.indexOf(s[1]);

List<int> parseCards(String s) =>
    s.split(' ').where((c) => c.isNotEmpty).map(parseCard).toList();

String cardText(int card) =>
    '${rankChars[rankOf(card)]}${const ['♠', '♥', '♦', '♣'][suitOf(card)]}';

String cardsText(Iterable<int> cards) => cards.map(cardText).join(' ');
