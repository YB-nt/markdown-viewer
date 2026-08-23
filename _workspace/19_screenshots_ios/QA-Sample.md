# Markdown Viewer QA

An iOS/iPadOS on-device verification document. It exercises **bold**, *italic*, `inline code`,
~~strikethrough~~ and [an underlined link](https://example.com).

> A blockquote line, used to check the left rule and the muted foreground color.
> It wraps across two lines on purpose.

## Chapter 1 — Inline styles

Paragraph text under a level-2 heading. The renderer must keep the paragraph color
distinct from the heading color, per `ref1.png`.

### 1.1 Nested heading

Deeper nesting exists so the outline tree has something to indent and fold.

#### 1.1.1 Third level

Level-4 heading to push the outline tree one more level in.

### 1.2 Lists

- Unordered item one
- Unordered item two
  - Nested unordered child
  - Another nested child
- Unordered item three

1. Ordered item one
2. Ordered item two
3. Ordered item three

- [x] Completed task item
- [ ] Incomplete task item

## Chapter 2 — Code

Fenced block with a language tag (highlighting is out of scope, monospace is not):

```swift
struct OutlineItem: Identifiable {
    let id: Int
    let level: Int
    let title: String
}
```

```
A fenced block with no language tag.
Second line, indented    spacing preserved.
```

## Chapter 3 — Tables

A plain GFM table with alignment:

| Left | Center | Right |
| :--- | :----: | ----: |
| a    | b      | 1     |
| ccc  | ddd    | 22    |

A table exercising colspan and rowspan:

| A | B | C |
| - | - | - |
| spans two columns || z |
| tall ^ | q | r |
| ^      | s | t |

### 3.1 After the tables

Trailing paragraph so the last heading has body content to scroll to.

## Chapter 4 — Scroll target

This is the final chapter. Selecting it in the outline should scroll the detail pane
all the way down here, and on compact iPhone width it should push the detail view.

### 4.1 Last leaf

End of document.
