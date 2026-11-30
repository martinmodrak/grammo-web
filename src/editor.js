import { Compartment, EditorState, Prec } from "@codemirror/state";
import { keymap } from "@codemirror/view";
import { EditorView, basicSetup } from "codemirror";
import { grammo } from "./grammo-language.js";
import { stan } from "./stan-language.js";

// Values accepted by the `language` property. Anything else means plain text.
const languages = { grammo, stan };
const languageExtension = (name) => languages[name] ?? [];

// Ctrl/Cmd+Enter is the compile shortcut, handled in Elm. CodeMirror would
// otherwise insert a blank line. Returning true claims the key without doing
// anything, and the event still bubbles up to the listener Elm has on document.
const ignoreCompileShortcut = Prec.highest(
  keymap.of([
    { key: "Ctrl-Enter", run: () => true },
    { key: "Meta-Enter", run: () => true },
  ]),
);

// <code-editor>: a CodeMirror editor that Elm can use like any other element.
// Elm sets the `value` property to pass text in, and listens for the
// `editor-change` event, whose `detail` is the new text. Setting the `readonly`
// property to true blocks editing but still allows selecting and copying. It is
// read once, when the element is added to the page. The `language` property
// ("grammo", "stan", or "" for plain text) picks the syntax highlighting and
// can change.
class CodeEditor extends HTMLElement {
  readonly = false;
  #view = null;
  #language = "";
  // A compartment is a slot in the editor's configuration that can be swapped
  // later without rebuilding the editor.
  #languageSlot = new Compartment();
  // Holds the text until the editor exists, because Elm sets properties before
  // it adds the element to the page.
  #initialValue = "";

  connectedCallback() {
    if (this.#view) return;
    this.#view = new EditorView({
      doc: this.#initialValue,
      parent: this,
      extensions: [
        ignoreCompileShortcut,
        basicSetup,
        EditorState.readOnly.of(this.readonly),
        this.#languageSlot.of(languageExtension(this.#language)),
        EditorView.updateListener.of((update) => {
          if (update.docChanged && !this.#applyingValue) {
            this.dispatchEvent(
              new CustomEvent("editor-change", { detail: update.state.doc.toString() }),
            );
          }
        }),
      ],
    });
  }

  // True while a change from Elm is applied, so it isn't reported back to Elm.
  #applyingValue = false;

  get language() {
    return this.#language;
  }

  set language(name) {
    if (name === this.#language) return;
    this.#language = name;
    this.#view?.dispatch({ effects: this.#languageSlot.reconfigure(languageExtension(name)) });
  }

  get value() {
    return this.#view ? this.#view.state.doc.toString() : this.#initialValue;
  }

  set value(text) {
    if (!this.#view) {
      this.#initialValue = text;
      return;
    }
    // Replacing the document moves the cursor, so only do it for a real change.
    // Elm echoes back what the user typed, and that must be a no-op.
    if (text === this.value) return;
    this.#applyingValue = true;
    this.#view.dispatch({ changes: { from: 0, to: this.#view.state.doc.length, insert: text } });
    this.#applyingValue = false;
  }
}

customElements.define("code-editor", CodeEditor);
