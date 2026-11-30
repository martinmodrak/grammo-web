// <dot-graph>: renders Graphviz DOT text as an SVG drawing.
// Elm sets the `dot` property. An empty string clears the drawing.
// The drawing is scaled to fit the element. Clicking it toggles the
// `actual-size` class, which shows it at full size with scrolling instead.

// The Graphviz engine is about 1.2 MB of WebAssembly packed into JS, so it is
// loaded with a dynamic import() the first time a graph is shown. Vite puts it
// in a separate file, which keeps the page's main bundle small.
let vizPromise = null;

function loadViz() {
  vizPromise ??= import("@viz-js/viz").then((viz) => viz.instance());
  return vizPromise;
}

class DotGraph extends HTMLElement {
  #dot = "";

  constructor() {
    super();
    this.addEventListener("click", () => {
      if (this.querySelector("svg")) this.classList.toggle("actual-size");
    });
  }

  // Attributes can't be added in the constructor, so the hint is set here.
  connectedCallback() {
    this.title = "Click to switch between fitting the pane and actual size";
  }

  get dot() {
    return this.#dot;
  }

  set dot(text) {
    if (text === this.#dot) return;
    this.#dot = text;
    this.#render(text);
  }

  async #render(text) {
    if (text === "") {
      this.replaceChildren();
      return;
    }
    let content;
    try {
      const viz = await loadViz();
      content = viz.renderSVGElement(text);
    } catch (error) {
      content = document.createElement("pre");
      content.className = "graph-error";
      content.textContent = `Could not draw the graph:\n${error.message}`;
    }
    // Loading is asynchronous, so a newer graph may have arrived meanwhile.
    if (text === this.#dot) {
      this.replaceChildren(content);
    }
  }
}

customElements.define("dot-graph", DotGraph);
