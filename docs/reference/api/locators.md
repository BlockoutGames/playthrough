# Locators

Finding what a player sees, acting on it, and the states an element can be in.

## Locator

A description of elements on one player's screen, resolved again each time it is used. Every
method that returns a locator searches inside the current one.

### Narrowing

| Method                                       | Returns                                                          |
| -------------------------------------------- | ---------------------------------------------------------------- |
| `getByText`, `getByRole`, `getByTestId`, `getByName`, `locator` | As on the client, inside this locator.          |
| `nth(n)`                                     | The `n`th match, from 1; `nth(-1)` is the last.                 |
| `first()` / `last()`                         | The first or last match.                                         |
| `filter({ hasText?, hasNotText?, visible? })` | The matches that do, or do not, contain a text, or are visible. |
| `all()`                                      | One locator per current match (resolves now).                    |

### Actions

Each waits until its element is visible, enabled, still and not covered (scrolling it into view
if a `ScrollingFrame` hides it), then acts. Each takes an optional `{ timeout = seconds }`.

| Method                                    | Does                                                                |
| ----------------------------------------- | ------------------------------------------------------------------- |
| `click({ button?, count?, offset? })`     | Clicks its centre (`offset`, a `Vector2`, moves the point). `button`: `"left"`, `"right"`, `"middle"`. |
| `dblclick()` / `rightClick()`             | A double click; a right click.                                      |
| `hover()`                                 | Moves the pointer over it.                                          |
| `fill(text, { submit? })`                 | Focuses a `TextBox`, replaces its text, and presses Enter when `submit` is true. |
| `clear()`                                 | Empties a `TextBox`.                                                |
| `type(text)`                              | Focuses a `TextBox` and types after its current text.              |
| `press(keys)`                             | Focuses it, then presses a key or chord.                            |
| `focus()`                                 | Focuses a `TextBox`, or selects a `GuiObject` for gamepad navigation. |
| `scrollIntoView()`                        | Scrolls every `ScrollingFrame` around it until it shows.           |
| `wheel(delta)`                            | Turns the wheel over it (negative scrolls down).                    |
| `waitFor({ state?, timeout? })`           | Waits until it is `"visible"` (default), `"hidden"`, `"attached"` or `"detached"`. |

### Reading

These read the current state at once, without waiting.

| Method                    | Returns                                                           |
| ------------------------- | ----------------------------------------------------------------- |
| `count()`                 | How many elements match.                                          |
| `isVisible()`             | Whether the single match is visible.                              |
| `isEnabled()`             | Whether the single match is enabled.                              |
| `textContent()`           | Its text (`ContentText` for rich text).                           |
| `allTextContents()`       | The text of every match.                                          |
| `getAttribute(name)`      | An attribute's value.                                             |
| `getProperty(name)`       | A property's value (it must cross the network: no instances).     |
| `boundingBox()`           | `{ x, y, width, height }` in GUI coordinates, or nil when hidden. |

## Element states

| State         | Means                                                                              |
| ------------- | ---------------------------------------------------------------------------------- |
| **visible**   | `Visible` on it and every `GuiObject` ancestor, its `ScreenGui` enabled, not fully transparent through a `CanvasGroup`, at least partly on screen and inside every clipping ancestor. Elements in `SurfaceGui`s and `BillboardGui`s are not supported yet. |
| **enabled**   | `Interactable` on it and every ancestor, no `Disabled` attribute set to true, and a `TextBox` has `TextEditable`. |
| **covered**   | The topmost `GuiObject` at its centre (`GetGuiObjectsAtPosition`) is neither it nor inside it. |
