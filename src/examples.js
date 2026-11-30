// The programs offered by the example picker, in display order.
// Each `source` is written as a multi-line template literal, so it reads exactly
// as it appears in the editor. Names must be unique.
export const examples = [
  {
    name: "Simple mixed model",
    source: `data {
  # If there's just a single DF, name can be omitted
  {y : numeric, x1 : numeric, group : factor}
}
normal(y, sigma, mu = ~x1 + (1 + x1 | group))
`,
  },
  {
    name: "Sharing random effect - explicit",
    source: `data {
  df1 : {y : numeric, x1 : numeric, group : factor},
  df2 : {y : numeric, x1 : numeric, x2 : numeric, group : factor}
}
r_shared = correlated_ranef(data = df1, 2, group)
normal(data = df1, y, sigma1, mu =  (~x1) + r_shared[group,1] + r_shared[group,2] * x1)
normal(data = df2, y, sigma2, mu = r_shared[group,1] + r_shared[group,2] * x1 + (~x1 + x2))
`,
  },
  {
    name: "Referencing unused dataframe",
    source: `data {
  df : {y : numeric, x1 : numeric, group : factor}
}
normal(data = df_unknown, y, sigma, mu = ~x1)
`,
  },
];
