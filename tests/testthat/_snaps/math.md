# parse errors name the problem and its position

    Code
      vl_tex("a + \\foo + b")
    Condition
      Error in `vl_tex()`:
      ! Can't parse the `vl_tex()` formula.
      x Unknown command `\foo` at position 5.
      i In `a + \foo + b`.
    Code
      vl_tex("\\frac{a}")
    Condition
      Error in `vl_tex()`:
      ! Can't parse the `vl_tex()` formula.
      x Missing argument for `\frac` at the end of the formula.
      i In `\frac{a}`.
    Code
      vl_tex("x^")
    Condition
      Error in `vl_tex()`:
      ! Can't parse the `vl_tex()` formula.
      x Missing argument for `^` at the end of the formula.
      i In `x^`.
    Code
      vl_tex("\\left( x")
    Condition
      Error in `vl_tex()`:
      ! Can't parse the `vl_tex()` formula.
      x `\left` without a matching `\right` at the end of the formula.
      i In `\left( x`.
    Code
      vl_tex("{a")
    Condition
      Error in `vl_tex()`:
      ! Can't parse the `vl_tex()` formula.
      x Missing closing brace `}` at the end of the formula.
      i In `{a`.

