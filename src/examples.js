// The programs offered by the example picker, in display order.
// Each `source` is written as a multi-line template literal, so it reads exactly
// as it appears in the editor. Names must be unique.
export const examples = [
  {
    name: "Short valid program",
    source: `data {
  df = {y = numeric, x1 = numeric, group = factor}
}
normal(data = df, y, sigma, mu = ~x1)
`,
  },
  {
    name: "Short invalid program",
    source: `aaa
`,
  },
];
