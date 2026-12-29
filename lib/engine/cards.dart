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

/// A set of cards in two numbers, much faster than a Set where hands are played
/// out many times. Browsers only have 32 bits to a number.
class CardSet {
  CardSet([List<int> cards = const []]) {
    addAll(cards);
  }

  CardSet.of(CardSet other)
      : _low = other._low,
        _high = other._high;

  int _low = 0;
  int _high = 0;

  bool contains(int card) =>
      (card < 26 ? _low >> card : _high >> (card - 26)) & 1 != 0;

  /// Whether it was not there yet.
  bool add(int card) {
    if (contains(card)) return false;
    if (card < 26) {
      _low |= 1 << card;
    } else {
      _high |= 1 << (card - 26);
    }
    return true;
  }

  void addAll(List<int> cards) {
    for (var i = 0; i < cards.length; i++) {
      add(cards[i]);
    }
  }
}
