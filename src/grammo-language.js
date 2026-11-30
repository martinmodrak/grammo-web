import { StreamLanguage } from "@codemirror/language";

// Syntax highlighting for Grammo, following the compiler's lexer and parser
// (grammo/lib/frontend/lexer.mll and parser.mly).

// Not reserved words: the parser only reads them as types after `:`.
const types = new Set(["numeric", "int", "factor"]);
const operator = /^[=+*~:|,]/;

// Peeks at what follows without consuming it.
const followedBy = (stream, pattern) => stream.match(pattern, false);
const lastCharBefore = (stream) => stream.string.slice(0, stream.start).trimEnd().slice(-1);

export const grammo = StreamLanguage.define({
  name: "grammo",
  // Open parentheses carry over lines, because a call may span several lines.
  // Inside one, `name =` is an argument; outside, it defines a variable.
  startState: () => ({ depth: 0 }),
  copyState: (state) => ({ depth: state.depth }),

  token(stream, state) {
    if (stream.eatSpace()) return null;
    if (stream.match(/^#.*/)) return "comment";
    if (stream.match(/^[0-9]+/)) return "number";

    const match = stream.match(/^[A-Za-z_][A-Za-z0-9_]*/);
    if (match) {
      const word = match[0];
      // The lexer rejects identifiers ending in "_": they are reserved for
      // names the compiler generates.
      if (word.endsWith("_")) return "invalid";
      if (word === "data") return "keyword";
      if (types.has(word) && lastCharBefore(stream) === ":") return "typeName";
      if (followedBy(stream, /^\s*\(/)) return "className";
      if (followedBy(stream, /^\s*:/)) return "variableName.definition";
      if (state.depth === 0 && followedBy(stream, /^\s*=/)) return "variableName.definition";
      return "variableName";
    }

    if (stream.eat("(")) {
      state.depth += 1;
      return null;
    }
    if (stream.eat(")")) {
      state.depth = Math.max(0, state.depth - 1);
      return null;
    }
    if (stream.match(/^[[\]{}]/)) return null;
    if (stream.match(operator)) return "operator";
    // Anything else is a character the lexer rejects.
    stream.next();
    return "invalid";
  },

  languageData: {
    commentTokens: { line: "#" },
  },
});
