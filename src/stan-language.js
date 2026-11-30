import { StreamLanguage } from "@codemirror/language";

// Syntax highlighting for Stan. The word lists and literal rules follow stanc3's
// lexer (src/frontend/lexer.mll). A stream parser reads one token at a time and
// returns a token name such as "keyword", which CodeMirror maps to a colour.

const words = (text) => new Set(text.trim().split(/\s+/));

// "transformed" and "generated" are handled separately, because the lexer only
// treats them as keywords when followed by their second word.
const blocks = words("functions data parameters model");
const keywords = words(`
  for in while if else break continue return profile print reject fatal_error
`);
const types = words(`
  void int real complex vector row_vector complex_vector complex_row_vector
  tuple array matrix complex_matrix ordered positive_ordered simplex unit_vector
  sum_to_zero_vector sum_to_zero_matrix cholesky_factor_corr cholesky_factor_cov
  corr_matrix cov_matrix column_stochastic_matrix row_stochastic_matrix
`);
// Variables that statements add to: `target += ...;`, `jacobian += ...;`.
const accumulators = words("target jacobian");
// Constraint names, highlighted only as in `real<lower=0, upper=1>`: right
// after `<` or `,` and followed by `=`. `real lower = 1;` is just a variable.
const constraints = words("lower upper offset multiplier");
const startsConstraint = (stream) =>
  /[<,]\s*$/.test(stream.string.slice(0, stream.start)) && stream.match(/^\s*=(?!=)/, false);

const digits = "[0-9]+(?:_[0-9]+)*";
const exponent = `[eE][+-]?${digits}`;
// Integers, reals and imaginary numbers: 3, 1_000, 2.5, .5, 1e-3, 2.5i.
const number = new RegExp(
  `^(?:${digits}(?:\\.(?:${digits})?)?(?:${exponent})?|\\.${digits}(?:${exponent})?)i?`,
);
const operator =
  /^(?:\.\*=|\.\/=|[+\-*/]=|%\/%|\.\*|\.\^|\.\/|\|\||&&|==|!=|<=|>=|[~=+\-*/%^\\'!?:<>|])/;

export const stan = StreamLanguage.define({
  name: "stan",
  // The only state carried from line to line: are we inside /* ... */?
  startState: () => ({ inComment: false }),

  token(stream, state) {
    if (state.inComment) {
      if (stream.skipTo("*/")) {
        stream.match("*/");
        state.inComment = false;
      } else {
        stream.skipToEnd();
      }
      return "comment";
    }
    if (stream.eatSpace()) return null;
    if (stream.match("//")) {
      stream.skipToEnd();
      return "comment";
    }
    if (stream.match("/*")) {
      state.inComment = true;
      return "comment";
    }
    if (stream.match(/^"[^"]*"/)) return "string";
    if (stream.match(number)) return "number";

    const match = stream.match(/^[A-Za-z][A-Za-z0-9_]*/);
    if (match) {
      const word = match[0];
      if (word === "transformed" && stream.match(/^\s+(?:data|parameters)\b/)) return "keyword";
      if (word === "generated" && stream.match(/^\s+quantities\b/)) return "keyword";
      if (blocks.has(word) || keywords.has(word)) return "keyword";
      if (types.has(word)) return "typeName";
      if (accumulators.has(word)) return "atom";
      // `stream.match(..., false)` peeks without consuming.
      if (constraints.has(word) && startsConstraint(stream)) return "keyword";
      return "variableName";
    }
    if (stream.match(operator)) return "operator";
    stream.next();
    return null;
  },

  languageData: {
    commentTokens: { line: "//", block: { open: "/*", close: "*/" } },
  },
});
