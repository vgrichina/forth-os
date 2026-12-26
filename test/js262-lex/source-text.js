// Include a non-Latin character so the lexer also sees wide source text. Ω
const sample = "plain Latin text";
const café = "caf\u00e9";
const Ω = "wide";
const escaped = "a\\z\"\n";
print(sample, caf\u00e9 === café, Ω, escaped.length, escaped.charCodeAt(4));
print("'ok'", "€".charCodeAt(0));
class Private {
  #x = 11;
  x = 18;
  value() { return this.#x + this.x; }
}
print(new Private().value());
const input = "AZaz019-:#";
print(input.toLowerCase(), input.toUpperCase());
print("éÀ".toLowerCase().split("").map(c => c.charCodeAt(0)).join());
print("ßµÿ".toUpperCase().split("").map(c => c.charCodeAt(0)).join());
