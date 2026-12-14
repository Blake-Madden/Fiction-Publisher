## Table of Contents

- [What is Fiction Publisher](#what-is-fiction-publisher)
- [Features](#features)
- [Building your Books](#building-your-books)
- [Metadata Options](#metadata-options)
- [Fiction Publisher Structure](#fiction-publisher-structure)
- [Your Book Structure](#your-book-structure)
- [Requirements](#requirements)


## What is Fiction Publisher
**Fiction Publisher** is a fork of [Open Publisher](https://github.com/chrisanthropic/Open-Publisher), redesigned to work with [Manuskript](https://github.com/olivierkes/manuskript)-structured projects.
It is a [PowerShell](https://github.com/PowerShell/PowerShell) script that wraps [Pandoc](https://github.com/jgm/pandoc) and LaTeX and uses a set of custom Pandoc templates (created with a focus on fiction).

Write your manuscript in markdown, configure a Pandoc [metadata](#metadata-options) file, run a build script, and receive some beautifully formatted ePub (including an Amazon KDP-ready ePub) and print-ready PDF books.

Refer [here](#your-book-structure) for the recommended file structure for your book.

## Features

#### PowerShell build script which creates
  - [X] PDF (print)
  - [X] ePub
  - [X] Amazon KDP ePub (with Amazon-specific series page)
  - [X] Word (using a **Draft** template)

#### Input formats
- [X] Supports Markdown files within [Manuskript](https://github.com/olivierkes/manuskript) folder structure

#### Configurable components for output (PDF and ePub)
- [X] Copyright page templates
  - [X] `creative-commons`
  - [X] `commercial`
- [X] Impression lines
- [X] Chapter heading templates (PDF only)
  - [X] `default`
  - [X] `romance-calligraphy`
  - [X] `romance-cursive`
  - [X] `scifi`
  - [X] `oldwest`
  - [X] `blockletter`
  - [X] `classic`
  - [X] `minimal`
  - [X] `fantasy`
  - [X] `noir`
  - [X] `watermark`
  - [X] `art-deco`
  - [X] `side-by-side`
  - [X] `marker`
  - [X] Or you can select styles from the [fncychap](https://www.ctan.org/pkg/fncychap) LaTeX package
- [X] Drop cap styles (PDF only, ePub uses a simple default format)
  - [X] `default` (same font as the body text)
  - [X] `romance`
  - [X] `blockletter`
  - [X] `scifi`
  - [X] `oldwest`
  - [X] `none`
- [X] Half-title page template (PDF only)
- [X] Publisher logo and name on the title page
- [X] Series page template
- [X] Colophon page template (PDF only, details typesetting information)
- [X] Author biography page template, with your website and social media links
- [X] Praise page template
- [X] Foreword and preface page templates
- [X] Map pages, including two-page spreads
- [X] Full-page illustrations
- [X] Chapter subtitles and epigraphs
- [X] Centered and right-aligned text
- [X] Letters and notes, with an optional handwriting font
- [X] Typed documents such as telegrams and reports, with an optional typewriter font
- [X] Text messages, shown as bubbles
- [X] Afterword, acknowledgments, reading group guide, and excerpt page templates
- [X] Running headers showing the author, title, chapter, or series (PDF only)
- [X] Customizable fonts for the main text, author name, and title

#### Adds formatting to output (PDF and ePub)
- [X] Adds header to start of chapters if missing (based on parent folder name)
- [X] Formats start of chapter with drop cap and small caps
- [X] Can convert `***` separators between scene breaks/POV changes with custom code (e.g., fleurons)
- [X] Unindents starting paragraph of new scenes/POV changes
- [X] Prevents widows and orphans of up to three lines (PDF only)
- [X] Supports [CriticMarkup](https://github.com/CriticMarkup/CriticMarkup-toolkit) syntax

#### Validation features
Every occurrence of an issue is reported, along with its file and line number.

- [X] Checks for paragraphs not separated by blank lines (this is recommended over ending lines with double spaces because it makes the intention clearer and avoids possible errors)
- [X] Checks for a hyphen surrounded by spaces (e.g., "word - word"), which was probably intended to be an em dash
- [X] Checks for correct ordering of closing quotation marks and commas/periods
- [X] Checks for Unicode ellipsis (should be three periods, "...")
- [X] Checks for repeated punctuation (e.g., "..", ".....", ",,", "!!", or "??")
- [X] Checks for en dash (`–` or `--`) at the end of a quote (should be an em dash)
- [X] Checks for en dash (`–` or `--`) between words (probably intended to be a hyphen or an em dash)
- [X] Checks for hyphen between numbers (should be an en dash)
- [X] Checks for extra spaces
- [X] Checks for spaces before punctuation (e.g., "Hello , world" or "Really ?")
- [X] Checks for missing spaces after punctuation (e.g., "wait,then" or "the door.She")
- [X] Checks for indenting spaces (these should not be hardcoded in source markdown files)
- [X] Checks for tabs
- [X] Checks for invisible characters (e.g., zero-width spaces, soft hyphens, and non-breaking spaces) that are often pasted in from word processors or web pages
- [X] Checks for a line that ends with space(s), followed by single newline (indicates ambiguous intention as to whether this should be a new paragraph [a full blank line is recommended here] or the same paragraph [the newline should be removed])
- [X] Checks for items that should be italicized (items are user-defined in metadata)
- [X] Checks for possessive suffixes being italicized
- [X] Checks for unbalanced italics/bold markers (`*` or `**` that isn't closed within the same paragraph)
- [X] Checks for stray periods or commas around '?' or '!'
- [X] Checks for dialogue that probably should end with a '?'
- [X] Checks for dialogue that probably should end with a ','
- [X] Checks for dialogue followed by a speech tag that is missing punctuation before the closing quote (e.g., “Hello” she said)
- [X] Checks for dialogue tags that start with a capitalized pronoun (e.g., “Hello,” She said)
- [X] Checks for unbalanced quotes (quotes that continue into the next paragraph are allowed)
- [X] Checks for lines that look like scene separators (e.g., `* * *`, `#`, `~~~`, or `---`), but won't be converted because they aren't `***`
- [X] Checks for placeholder text marked with `[[...]]` (e.g., `[[insert scene here]]`) in your markdown and `config.yml`, and renders it in red uppercase. Quote placeholder values in `config.yml` (e.g., `title: "[[Untitled]]"`).

## Building your Books

### Set Up a Book Project
- Keep your project wherever you like. Refer [here](#your-book-structure) for a description of how your book project should be organized.
- Run "Config.ps1" on your book's folder:

      pwsh -File Config.ps1 -BookFolder /path/to/your/book

  This adds a skeleton "config.yml" (if the book doesn't already have one) and a ".vscode/tasks.json" for building the book from VS Codium / VS Code.
  The "tasks.json" is replaced each time "Config.ps1" is run, so don't customize it.
  If the book already has its own "tasks.json", it is left as is.
- Copy any custom fonts that you wish to use into the "Pandoc/fonts" folder.

### Update Your Metadata
Each book project contains a "config.yml", which is used to define metadata about your book. Refer to the [Metadata Documentation](#metadata-options) for more information.

### Build Your Book
Use the "Build.ps1" script to build your book, passing it your book's folder:

    pwsh -File Build.ps1 -BookFolder /path/to/your/book

The finished files are written to a "Fiction-Publisher-Output" folder inside your book's folder, and are named after the book's folder.

> **Note:** Each build deletes and recreates the "Fiction-Publisher-Output" folder, so don't keep anything else in it.
(If a folder with that name already exists but wasn't created by a build, the build stops rather than deleting it.)
If a build fails, its "build" subfolder is kept for troubleshooting. It contains the generated LaTeX pages and the processed markdown.

Any formatting issues found in your source files are saved to `Fiction-Publisher-Output/<book> Format Warnings.log`.

Any errors or warnings from Pandoc (including LaTeX errors and characters missing from a font) are saved to `Fiction-Publisher-Output/<book> Build Errors.log`.

Before building, the script checks that:

- **Pandoc** and **LuaLaTeX** (or **XeLaTeX**, refer to **pdf-engine**) are available
- LaTeX packages needed for the print PDF are installed
- Book project is valid

### Try the Example
The "Example" folder is a short sample book with deliberate formatting mistakes.
Configure it first (this adds its VS Codium/VS Code build tasks), then build it to see the warnings that the script reports:

    pwsh -File Config.ps1 -BookFolder Example
    pwsh -File Build.ps1 -BookFolder Example

The print PDF looks like this (blank pages not shown):

Front matter:

![Front matter of the example book](docs/example-frontmatter.png)

Body:

![Body of the example book](docs/example-body.png)

Back matter:

![Back matter of the example book](docs/example-backmatter.png)

### Using VS Codium / VS Code

- Run "Config.ps1" on your book's folder like normal.
- Open your book's folder in VS Codium/VS Code.
- Run the **Build Book** task (`Ctrl+Shift+B`, or `Cmd+Shift+B` on macOS): this will build the output and display any errors or formatting warnings.
  Formatting warnings for your source files are also listed in the Problems panel (with file and line number).
  Clicking a warning opens the file at that line.
- Run the **Open Format Warnings Log** task to open the book's "Format Warnings.log".

These tasks refer to "Build.ps1" by its full path, so if you move or update the "Fiction-Publisher" folder, run "Config.ps1" on the book again to update them.

Opening the "Fiction-Publisher" folder itself provides the same tasks (plus **Configure Book**, which runs "Config.ps1"), which ask for the book's folder each time.

The optional PowerShell extension (search for "PowerShell" in the Extensions view) adds syntax highlighting and debugging for the scripts.

## Metadata Options

The following can be specified in a book project's "config.yml" file (which should be in the root of the book project's folder)

### Title & Author

- **title**: Title of your book
- **title-latex**: LaTeX-formatted title (will override "title" value on the title and half-title pages of PDF output)
  - The value is inserted as raw LaTeX, so you have full control over formatting (color, italics, small caps, line breaks, etc.). The configured title font and `title-font-pointsize` are still applied around it.
  - A `raggedrighttitle` environment is available for multi-line titles to make them ragged right. It takes a parameter specifying the width of the left and right margins.
  - Quote the value in `config.yml` (single quotes are safest) so backslashes and special characters (`&`, `\\`, `%`, etc.) survive YAML parsing.
  - Named colors (e.g., `MidnightBlue`, `ForestGreen`) are available via `xcolor`'s `dvipsnames`/`svgnames` sets; basic colors (`red`, `blue`, ...) always work.
  - For the subtitle, **subtitle-latex** works the same way (raw LaTeX, no wrapper).
- **title-page-top-margin**: How much space should be above the title on the title page (default is 4cm). This is useful if you need to add illustrator information to the title page and need a smaller top margin to make it all fit on one page
- **main-font**: The main body font for PDF output (can be a TTF/OTF filename in the "Pandoc/fonts" folder or font name). Default is Cochineal
- **main-font-bold**, **main-font-italic**, **main-font-bold-italic**: The bold, italic, and bold italic variants of **main-font** (TTF/OTF filenames in the "Pandoc/fonts" folder or font names).
  These are needed when **main-font** is a font file; an installed font name will find its variants automatically
- **letter-font**: The font for letters and notes, such as `CedarvilleCursive-Regular.ttf` (can be a TTF/OTF filename in the "Pandoc/fonts" folder or font name). A font file is also embedded in the ePub. Default is the main font
- **letter-font-scale**: The size of **letter-font**, relative to the main text. Handwriting fonts usually look small at the same size. Default is `1.2`
- **typed-font**: The typewriter font for typed documents and the `noir` chapter heading theme (can be a TTF/OTF filename in the "Pandoc/fonts" folder or font name). A font file is also embedded in the ePub. Default is `SpecialElite-Regular.ttf`
- **typed-font-scale**: The size of **typed-font**, relative to the main text. Default is `1`
- **title-font**: The font for the book title on the title and half-title pages (can be a TTF/OTF filename in the "Pandoc/fonts" folder or font name)
- **title-font-pointsize**: Font size of title in PDF output (default is 50)
- **subtitle**: Optional subtitle
- **subtitle-latex**: LaTeX-formatted subtitle (will override "subtitle" value on the title page of PDF output)
- **author**: Author name
- **series**: Name of the series the book belongs to, for the running header
- **author-font**: The font for the author's name on the title page (can be a TTF/OTF filename in the "Pandoc/fonts" folder or font name)
- **author-by-header**: The "By" label that appears above the author on the title page (default is blank)
- **email**: Author e-mail
- **website**: Author website

### Book Info

- **type**: Genre of your book
- **lang**: A string value in BCP 47 format: http://tools.ietf.org/html/bcp47 (e.g., en-US).
  For languages other than English, install that language's TeX Live packages (e.g., `tlmgr install babel-french hyphen-french`)
- **date**: YYYY-MM-DD
- **year**: YYYY

- **identifier**:
  - **scheme**: UUID
  - **text**: A unique UUID for your ebook ("Config.ps1" generates one for you)

### Cover

- **cover-image**: The path to the ePub cover image, relative to the book's folder (e.g., `images/cover.jpg` for "MyBook/images/cover.jpg")

### Copyright Page

- **copyright-page**: Which copyright page template to use. Templates to select from are available in the "Pandoc/templates/copyright" folder (e.g., `creative-commons` and `commercial`)

- **contributors**:
  - **designer**: Who designed your book/cover
  - **cover-artist**: Who created the art of your book cover
  - **editor**: Who edited your book
  - **illustrator**: Who did the interior illustrations (will appear on the title page)
- **designer-header**, **cover-artist-header**, **editor-header**, **illustrator-header**: The labels before each contributor on the copyright page (defaults are "Design:", "Cover Artist:", "Editor:", and "Illustrator:")
- **illustrated-by-header**: The label above the illustrator on the title page (default is "Illustrated by")
- **copyright-header**: The word before the © on the copyright page (default is "Copyright")
- **isbn-paperback-header**, **isbn-hardcover-header**, **isbn-epub-header**: The format names after each ISBN on the copyright page (defaults are "paperback", "hardcover", and "ePub")

- **publisher**: Publisher of your book, also shown at the bottom of the title page
- **publisher-city**: The publisher's city (or cities) shown under the publisher on the title page (e.g., `New York · London`)
- **publisher-logo**: Path to your imprint's logo, a PNG or JPEG shown above the publisher at the bottom of the title page (e.g., `images/logo.png`)
- **printed-by-header**: The text before the publisher in the "Printed by" line on the `commercial` PDF copyright page (default is "Printed by")
- **publisher-address-latex**: LaTeX-formatted publisher address (used on PDF copyright page)
- **publisher-address-html**: HTML-formatted publisher address (used on ePub copyright page)
- **moral-rights**: `true` to add "The moral right of the author has been asserted." to the copyright page, a line common in UK books (default is `false`)
- **moral-rights-statement**: The moral rights sentence, if you want different wording
- **fiction-disclaimer**: `true` to add a "This is a work of fiction..." statement to the copyright page (default is `true`)
- **fiction-disclaimer-statement**: The fiction disclaimer, if you want different wording
- **all-rights-reserved**: The "All rights reserved..." statement on the `commercial` copyright page (default is the English statement)
- **request-permissions**: The text before the author's e-mail on the `commercial` copyright page (default is "To request permissions, contact the author at")
- **some-rights-reserved**, **published-by-header**: The "Some rights reserved." and "Published by" text on the `creative-commons` copyright page
- **cc-license-statement**: The license sentence on the `creative-commons` copyright page
- **cc-free-header**, **cc-terms-header**: The lines introducing the license's freedoms and terms
- **cc-share-header**, **cc-share**, **cc-adapt-header**, **cc-adapt**, **cc-attribution-header**, **cc-attribution**, **cc-noncommercial-header**, **cc-noncommercial**, **cc-sharealike-header**, **cc-sharealike**, **cc-no-restrictions-header**, **cc-no-restrictions**: The bold label and the text of each license item
- **stripped-book-notice**: The boxed "If you purchased this book without a cover..." notice on the `commercial` PDF copyright page (default is the English notice)
- **rights**: A single sentence regarding the licensing of your book (used as EPUB metadata only)

- **paperback-isbn-13**: Optional 13 digit ISBN of your paperback book
- **hardcover-isbn-13**: Optional 13 digit ISBN of your hardcover book
- **epub-isbn-13**: Optional 13 digit ISBN of your ePub book
- **paperback-isbn-10**: Optional 10 digit ISBN of your paperback book
- **hardcover-isbn-10**: Optional 10 digit ISBN of your hardcover book
- **epub-isbn-10**: Optional 10 digit ISBN of your ePub book
- **first-paperback-date**: Publication date of first paperback edition
- **lcc-info-latex**: LaTeX-formatted Library of Congress Cataloging-in-Publication Data (used on PDF copyright page)
- **first-paperback-header**: The text before the first paperback edition date on the `commercial` copyright page (default is "First paperback edition")
- **lcc-info-header**: The heading above the Library of Congress data on the `commercial` copyright page (default is "Library of Congress Cataloging-in-Publication Data:")
- **lcc-info-html**: HTML-formatted Library of Congress Cataloging-in-Publication Data (used on ePub copyright page)

- **impression-line-years**: The year part of the impression number/printer line (years run right-to-left, and are usually 2-digit)
- **impression-line-printings**: The print-run part of the impression number/printer line (number run left-to-right)

### Praise Page

- **praise**: Optional list of review quotes, shown on the first page of the book. Each has a `quote` and a `source`. Quotation marks are added in the style of the book's language.
- **praise-title**: The praise page's heading (default is `Praise for` and the title)

```yaml
praise:
    - quote: A storm of a novel. I read it with the lights on.
      source: Jane Smith, author of *The Long Rain*
```

### Dedication Page

- **dedication**: Optional dedication

### Epigraph Page

- **epigraph**: Optional quote shown on a page before the first chapter
- **epigraph-source**: Who or what the epigraph is from
- **epigraph-quote**: `false` to hide the large opening quote mark. Default is `true`.

### Foreword

- **foreword**: Optional foreword, usually written by someone other than the author. It follows the table of contents and opens with a drop cap.
- **foreword-author**: Who wrote the foreword, shown as its sign-off
- **foreword-title**: The foreword's heading (default is `Foreword`), for example `Vorwort`.

### Preface

- **preface**: Optional preface written by the author. It follows the foreword and opens with a drop cap.
- **preface-signoff**: The preface's sign-off, for example the author's initials or the place and date it was written
- **preface-title**: The preface's heading (default is `Preface`), for example `Préface`.

### Maps

- **maps**: Optional list of maps, shown just before the first chapter. Each has:
    - **image**: Path to the map, relative to the book's folder (e.g., `images/map.png`)
    - **image-epub**: The ePub's map, if different from **image**
    - **title**: The map's name, shown under it in the ePub
    - **spread**: `true` to print the map across a left and right page. Default is `false`.

Maps are printed to the edge of the page, so they need **bleed** to be `true`.
A map covers its page, and any part that doesn't fit is cut off at the edges.
Keep labels at least 0.5in from the edges, and away from the middle of a spread, where the pages are bound.
For print, use an image of at least 300 DPI at its printed size.
For 6x9 inches, a map is 6.125x9.25 inches and a spread is 12.25x9.25 inches.
For a black-and-white interior, use a grayscale image and check that its regions are still easy to tell apart.
Use **image-epub** to keep a color version in the ePub.

```yaml
maps:
    - image: images/kingdom.png
      image-epub: images/kingdom-color.png
      title: The Kingdom of Meldorf
      spread: true
```

### Cast of Characters

- **cast**: Optional list of characters, shown just before the first chapter. Each group has:
    - **group**: The group's heading, such as a family or faction. Leave it out for an ungrouped list.
    - **characters**: The group's characters, each with a **name** and a short **description**
- **cast-title**: The cast's heading (default is `Cast of Characters`), for example `Dramatis Personae`.

```yaml
cast:
    - group: House Varenne
      characters:
          - name: Elena Voss
            description: a cartographer with debts
          - name: Lord Varenne
            description: her patron
```

### Content Note

- **content-note**: Optional note to the reader about difficult themes, shown on its own page just before the first chapter
- **content-note-title**: The content note's heading (default is `Content Note`), for example `A Note to the Reader`.

### Table of Contents

- **toc**: Whether to include a table of contents in the print output (`true` or `false`)
- **toc-title**: The header text for the Table of Contents
- **toc-depth**: How many heading levels the Table of Contents in the print output shows (`0` for chapters only, `1` to also show sections [headings marked with `##`], and so on)

### Series Page

- **series-books**: Optional list of books to include on the series page. Each can have:
    - **title**: Title of the book
    - **title-latex**: LaTeX-formatted title for PDF output (will override **title**)
    - **subtitle**: Subtitle of the book
    - **subtitle-latex**: LaTeX-formatted subtitle for PDF output (will override **subtitle**)
    - **link**: Store link for the book (used in the Amazon ePub)
- **series-header**: Header that should appear on the series title page (default is "Also Available")

### Colophon

- **colophon**: Whether to include a colophon page (detailing typesetting information) in the print output
- **colophon-created-with**: The colophon's first sentence (default is "This book was created using LaTeX.")
- **colophon-main-font-header**, **colophon-title-font-header**, **colophon-chapter-font-header**, **colophon-author-font-header**, **colophon-drop-cap-font-header**, **colophon-letter-font-header**, **colophon-typed-font-header**: The text before each font name in the colophon (defaults are "The main font was set in", "Title was set in", "Chapter headings were set in", "Author name was set in", "Drop caps were set in", "Letters were set in", and "Typed documents were set in")

### Backmatter
These pages follow the story in this order. A page is left out if its value isn't set.
Values are Markdown, so use a YAML block (`|`) for multiple paragraphs.

- **glossary**: Terms and their definitions, in two columns in print. Each group has an optional **group** heading and its **terms**, each with a **term**, a **definition**, and an optional **pronunciation**. Terms appear in the order listed.
- **glossary-title**: The glossary's heading (default is `Glossary`)
- **call-to-action**: A note asking readers to leave a review or join a newsletter, signed by the author and shown right after the story
- **call-to-action-title**: The call to action's heading (default is `Before You Go`)
- **call-to-action-links**: The call to action's links, shown as buttons in the ePub and as web addresses in print. Each has a **label**, a **link**, and an optional **link-amazon** for the Amazon ePub. Short addresses work best in print.
- **afterword**: Afterword, which opens with a drop cap and is signed by the author
- **afterword-title**: The afterword's heading (default is `Afterword`)
- **acknowledgments**: Acknowledgments
- **acknowledgments-title**: The acknowledgments' heading (default is `Acknowledgments`)
- **reading-group-guide**: Discussion questions, written as a numbered list
- **reading-group-guide-title**: The reading group guide's heading (default is `Reading Group Guide`)
- **reading-group-subtitle**: The subheading above the questions (default is `Questions and Topics for Discussion`)
- **reading-group-intro**: Introduction shown above the questions
- **author-bio**: Author biography
- **author-bio-title**: The author biography's heading (default is `About the Author`)
- **author-links**: Your social media and other links, shown under the author biography after your **website**.
  Each has a **label** and a **link**.
  They're links in the ePub, and web addresses in print.
- **website-header**: The label of your website under the author biography (default is `Website`)
- **excerpt**: Opening of your next book, which starts with a drop cap
- **excerpt-title**: Title of the book that the excerpt is from
- **excerpt-note**: Line shown under the excerpt's title (e.g., `Coming Soon`)
- **excerpt-heading**: The excerpt's heading when `excerpt-title` is not set (default is `Excerpt`)
- **excerpt-preview**: The line above the excerpt's title (default is `A Preview of`)
- **excerpt-closing**: The line that ends the excerpt (default is `To be continued…`)
- **afterword-flourish**: Number of the [pgfornament](https://ctan.org/pkg/pgfornament) ornament above the afterword's sign-off, or `none` to leave it out. Default is `none`.
- **backmatter-flourish**: Number of the [pgfornament](https://ctan.org/pkg/pgfornament) ornament that closes the acknowledgments and excerpt, or `none` to leave it out. Default is `88`.

The colophon is the last page of the print output.

### Page Formatting
- **paper-height**: The height of the paper for print output. Default is `9in`.
- **paper-width**: The width of the paper for print output. Default is `6in`.
- **top-margin**: The top margin in the print output, with the running header inside it. Default is `30mm`.
- **bottom-margin**: The bottom margin in the print output. Default is `27mm`.
- **inner-margin**: The inner/gutter margin in the print output. Default is `22mm`.
  Thicker books need a wider gutter, since more of the page curves into the binding. KDP's minimums are:

  | Pages   | Inner margin |
  |---------|--------------|
  | 24–150  | 0.375in      |
  | 151–300 | 0.5in        |
  | 301–500 | 0.625in      |
  | 501–700 | 0.75in       |
  | 701–828 | 0.875in      |

  These are minimums, so adding 0.125in or so makes the text easier to read near the spine.
- **outer-margin**: The outer margin in the print output. Default is `19mm`.
- **font-size**: The body font size in points for print output. Default is `11`. Large print editions usually use `16` or more.
- **line-spacing**: The line spacing for print output, as a multiple of the font's normal spacing. Default is `1.3`.
- **bleed**: `true` to add a 0.125in bleed to the outside, top, and bottom edges of the print PDF, which KDP and IngramSpark need when artwork reaches the edge of the page. Default is `false`.
  The page size and margins are the trimmed sizes, so the text stays in the same place.
  Choose the bleed option when uploading the PDF to the printer.

- **fancy-chapter**: Chapter heading style from the [fncychap](https://www.ctan.org/pkg/fncychap) library (PDF output only).
  Styles include `Sonny`, `Lenny`, `Glenn`, `Conny`, `Rejne`, `Bjarne`, and `Bjornstrup`
- **chapter-heading**: The name of the custom chapter heading theme to use (`default`, `romance-calligraphy`, `romance-cursive`, `scifi`, `oldwest`, `blockletter`, `classic`, `minimal`, `fantasy`, `noir`, `watermark`, `art-deco`, `side-by-side`, `marker`).
  Note that using **fancy-chapter** will override this

  ![Chapter heading styles](docs/chapter-headings.png)

- **chapter-image**: Artwork shown above every chapter heading, for example `images/chapter.png`.
  (It isn't shown in the PDF when **fancy-chapter** is used.)
  For print, use a grayscale image of at least 300 DPI at its printed size. Avoid transparency when **pdf-x** is `true`.
- **chapter-image-epub**: Artwork for the ePub's chapter headings, if different from **chapter-image**.
  A PNG with transparency works best, since it blends with e-readers' sepia and dark themes.
- **chapter-image-width**: The width of the chapter heading artwork, such as `2in` or `50mm`. Default is `1.5in`.

- **chapter-name**: The word used for "Chapter" (default is `Chapter`), for example `Kapitel` or `Part`.
  PDF output uses it in chapter headings and in running headers that show the chapter number.
  ePub output uses it for chapters with no title.
  Spelled-out numbers follow **lang**.
- **hide-chapter-name**: `true` to show only the chapter number, such as "7" instead of "Chapter 7". Default is `false`.
- **chapter-number-words**: `true` to spell out chapter numbers in PDF chapter headings and running headers (e.g., "Chapter One"). Default is `false`.
- **part-name**: The word used for "Part" on part pages (default is `Part`), for example `Teil`.
  PDF part numbers are spelled out when **chapter-number-words** is `true` and Roman numerals otherwise.
  ePub part numbers are Roman numerals.

- **unnumbered-chapters**: Semicolon-separated list of chapter folder names (without the number prefix) that are unnumbered chapters, such as a prologue (default is `Prologue; Epilogue`).
  Names are case-insensitive, and underscores in folder names match spaces.
  Setting this replaces the defaults, so include `Prologue` and `Epilogue` if you still want them (e.g., `Prologue; Interlude; Epilogue`).

- **Chapter with no title**: A chapter whose heading should show only "Chapter N" (no separate title) can be created by:
  - naming its folder with only a number (e.g., `02`)
  - naming with a trailing hyphen (e.g., `02-`)
  - or by writing an empty top-level heading (`# `) in its first scene
  The print PDF shows "Chapter N" via the chapter label, and the ePub shows "Chapter N" as the heading and in the table of contents.

- **drop-cap-style**: The drop cap style to use for first letter at the start of each chapter (`default`, `romance`, `blockletter`, `scifi`, `oldwest`, `none`)
- **drop-cap-color**: The color of the drop cap, such as `LightGray` or `MidnightBlue`. Named colors from `xcolor`'s `dvipsnames`/`svgnames` sets are supported. Default is `black`.

- **page-number-position**: Where page numbers appear in the PDF (`header`, `bottom-center`, `bottom-outer`).
  Bottom page numbers are also shown on chapter opening pages.
  Default is `header`.
- **running-head-verso**: What the running header shows on left-hand pages (`author`, `title`, `chapter`, `series`). Default is `author`.
- **running-head-recto**: What the running header shows on right-hand pages, with the same choices. Default is `title`.
- **running-head-chapter-number**: `true` to show "Chapter 3 --" before the chapter's title in the running header.
  A chapter with no title always shows its number.
  Default is `false`.

- **scene-separator-latex**: LaTeX code to replace `***` sequences between scenes (used for PDF output)
- **scene-separator-html**: HTML code to replace `***` sequences between scenes (used for ePub output)

- **hyphenation-exceptions**: Space-separated list of hyphenation exceptions (PDF only).
  A word without internal hyphens (e.g., `McKinley`) is never split across a line.
  A word with hyphens (e.g., `man-u-script`) marks allowed break points. Useful for character names.
  The older `no-hyphenate-list` key still works as an alias.

### Extra

- **header-includes**: Raw content to embed in the template file's header (e.g., LaTeX commands)

### Validation & Testing

- **emphasis-check**: Semicolon-separated list of phrases that should be italicized.
  If they are not, a warning will be logged while building.
  Examples can be the names of ships or foreign words.
- **copyedit**: `true` to draw an outline around the various sections in the print output and show marginal notes in the print output (useful if using [CriticMarkup](https://github.com/CriticMarkup/CriticMarkup-toolkit)).
  Lines that stick out past the right margin are marked with a black bar.
  Fix these by rewording or by adding break points to **hyphenation-exceptions**.
  (Placeholder text is still shown in red, but isn't reported as a warning.)

### Build Options

- **build-draft**: `false` to not build a draft copy. Default is `true`.
- **build-epub**: `false` to not build an ePub file. Default is `true`.
- **build-amazon-epub**: `false` to not build the Amazon KDP ePub, `<book>-amazon.epub`. Default is `true`.
- **build-print**: `false` to not build a PDF file. Default is `true`.
- **pdf-x**: `true` to make the print PDF PDF/X-1a:2001 compliant, which IngramSpark asks for and KDP prefers. Default is `false`.
  Colors are converted to CMYK, so use grayscale or CMYK images without transparency.
  The build warns about print images that are RGB or have transparency.
- **pdf-engine**: The TeX engine for the print PDF, `lualatex` or `xelatex`.
  Default is `lualatex`, which also evens out word spacing by slightly stretching or shrinking letters.

## Fiction Publisher Structure
The following folders in "Fiction-Publisher" hold the resources that the build uses:

![Fiction Publisher folder structure](docs/fiction-publisher-structure.svg)

### Pandoc
This directory holds the stylesheet, templates, and fonts used by Pandoc.

#### Pandoc/css
This is the stylesheet used when creating ePub and Amazon ePub files.

#### Pandoc/templates
This folder contains the custom templates Fiction-Publisher uses when converting files with Pandoc.
The main templates are "custom-print.tex" (print PDF), "custom-epub.html" (ePub), and "draft.docx" (the reference document for the Word draft).

##### Pandoc/templates/backmatter
This folder contains the afterword, acknowledgments, reading group guide, and excerpt page templates, which display those fields from your **config.yml** file.

##### Pandoc/templates/biography
This folder contains the author biography page templates, which display the `author-bio` field from your **config.yml** file.

##### Pandoc/templates/chapter-heading
This folder contains the custom chapter heading templates (PDF only).
You can select which template to use using the `chapter-heading` field in your **config.yml** file.

##### Pandoc/templates/colophon
This folder contains the colophon page template (PDF only), which is included when the `colophon` field in your **config.yml** file is `true`.

##### Pandoc/templates/copyright
This folder contains the custom copyright templates. You can select which template to use using the `copyright-page` field in your **config.yml** file.

##### Pandoc/templates/foreword
This folder contains the foreword page templates, which display the `foreword` field from your **config.yml** file.

##### Pandoc/templates/glossary
This folder contains the glossary templates, which display the `glossary` from your **config.yml** file.

##### Pandoc/templates/half-titlepage
This folder contains the half-title page template (PDF only).

##### Pandoc/templates/call-to-action
This folder contains the call to action templates, which display the `call-to-action` from your **config.yml** file.

##### Pandoc/templates/cast
This folder contains the ePub cast of characters template, which displays the `cast` from your **config.yml** file.

##### Pandoc/templates/content-note
This folder contains the ePub content note template, which displays the `content-note` from your **config.yml** file.

##### Pandoc/templates/maps
This folder contains the map page templates, which display the `maps` from your **config.yml** file.

##### Pandoc/templates/praise
This folder contains the praise page templates, which display the `praise` quotes from your **config.yml** file.

##### Pandoc/templates/preface
This folder contains the preface page templates, which display the `preface` field from your **config.yml** file.

##### Pandoc/templates/seriespage
This folder contains the series page templates (including the Amazon KDP version), which list the `series-books` entries from your **config.yml** file.

#### Pandoc/fonts
This folder contains any font files (TTF, OTF) you would like to use in your PDF output.

The following fonts are included, licensed under the [SIL Open Font License](https://openfontlicense.org) (see the `*-OFL.txt` files):
- [Cochineal](https://ctan.org/pkg/cochineal): the default main font
- [Orbitron](https://github.com/theleagueof/orbitron): used by the `scifi` drop cap and chapter heading styles
- [Chunk Five](https://github.com/theleagueof/chunk): used by the `oldwest` drop cap and chapter heading styles
- [Miama Nueva](https://ctan.org/pkg/miama): used by the `romance-cursive` chapter heading style
- [Cedarville Cursive](https://fonts.google.com/specimen/Cedarville+Cursive): a handwriting font for **letter-font**

The following font is included, licensed under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) (see `SpecialElite-Regular-LICENSE.txt`):
- [Special Elite](https://fonts.google.com/specimen/Special+Elite): the default **typed-font**, used by typed documents and the `noir` chapter heading style

The following font is included, licensed under the [GUST Font License](http://www.gust.org.pl/fonts/licenses/GUST-FONT-LICENSE.txt):
- [TeX Gyre Chorus](http://www.gust.org.pl/projects/e-foundry/tex-gyre): used by the `romance` drop cap style and `fantasy` chapter heading style

## Your Book Structure
The following is the folder structure that your book projects should be in (i.e., [Manuskript](https://github.com/olivierkes/manuskript) format):

![Book folder structure](docs/book-structure.svg)

A book folder should have the following:

- A "config.yml" file with [build settings](#metadata-options).
- A subfolder named "outline" which contains the chapters.
  - In the "outline" folder, there should be a subfolder for each chapter, prefixed with a 2-digit number and hyphen. (This will inform the build script about how to order the chapters.)
    A folder whose name is only a number (e.g., `02`) or a number and hyphen (e.g., `02-`) creates a chapter with no title (see **Chapter with no title** above).
    - A chapter folder named "Prologue" or "Epilogue" (e.g., "00-Prologue") is an unnumbered chapter.
      Its title appears as is (with no "Chapter N" label) and in the TOC, and it isn't counted in the chapter numbering.
      Other names (e.g., "Interlude" or names in another language) can be set with **unnumbered-chapters** in "config.yml".
      Any other chapter can be made unnumbered by adding `{-}` to the end of its heading (e.g., `# Interlude {-}`).
    - In each chapter folder, there should be a separate Markdown file for each scene. (A numeric prefix on these files will inform the build script of their order; pad with leading zeros, e.g. 00-, 01-, since sorting is lexicographic.) It is recommended to add a `***` at the end of each Markdown file (except for the last one) in a chapter if you wish to have scene separators added.
  - To divide the book into parts, put chapter folders inside a numbered part folder, such as `01-The_Storm/01-A_Dark_and_Stormy_Night/00-Scene.md`.
    Each part opens with a "Part I" page showing the folder's title.
- An optional "images" folder for your artwork, such as the cover and maps.
  It is copied into the build, so refer to its files as `images/...`, for example `cover-image: images/cover.jpg`.
- Full-page illustrations go in a scene file, on a line by themselves, followed by `{.full-page}`:
  `![The dragon over the city](images/dragon.jpg){.full-page}`.
  The text in brackets describes the image for screen readers.
  In print, the text fills the current page and the illustration covers the next page out to the edge, like a map, so it needs **bleed** to be `true`.
  In the ePub, it is shown on a page of its own.
- A chapter subtitle or epigraph goes at the top of the chapter's first scene, after its heading (if it has one).
  The subtitle is shown under the chapter's title, and the epigraph between the heading and the text.
  An epigraph's last paragraph is its source if it starts with a dash.

  ```
  ::: subtitle
  Harbor House, 1889
  :::

  ::: epigraph
  The sea has never been friendly to man.

  — Joseph Conrad
  :::
  ```
- Text such as a sign or an inscription can be centered or right-aligned with a `::: center` or `::: right` block:

  ```
  ::: center
  NO ROOM AT THE INN
  :::
  ```
- A letter or note goes in a `::: letter` block, which is set in from the margins and uses **letter-font**.
  Its first paragraph is the greeting, and its last paragraph is the signature if it starts with a dash (which is removed in the built books).

  ```
  ::: letter
  Dear Mabel,

  Leave the lamp in the window, and I will know you are safe.

  Yours in haste,

  — A friend from the harbor
  :::
  ```
- A typed document, such as a telegram or report, goes in a `::: typed` block, which uses **typed-font**.
  Like a typed page, its paragraphs aren't indented and have a blank line between them.
  Its signature works like a letter's, but stays at the left margin.

  ```
  ::: typed
  SECOND STORM EXPECTED TONIGHT STOP MOVE TO HIGH GROUND BEFORE DARK STOP

  -- HARBOR MASTER
  :::
  ```
- Text messages go in a `::: texts` block, with each message on its own line as `Name: message`.
  The first sender is the phone's owner, whose messages are on the right.
- (To change the owner, use `::: {.texts me="Harold"}`.)
  A line without a name, such as a time, is centered between the messages.
- Note that Emoji can't be shown in the print book, and a warning will be issued if any are detected.

  ```
  ::: texts
  *11:42 PM*
  Mabel: Did you hear that?
  Harold: Go back to sleep.
  :::
  ```

### Fiction-Publisher-Output
This folder holds your finished book in each format you've built, along with any "Format Warnings" and "Build Errors" logs (refer to [Build Your Book](#build-your-book) for details).

## Requirements
**Fiction Publisher** needs the following tools to be installed in order to work:

### Pandoc
[Pandoc](http://pandoc.org/) - converts _from_ many file formats _to_ many other file formats.
For our purposes, it converts our markdown files to ePub, PDF, and Word.

### LaTeX / TexLive / MiKTeX
[LaTeX](https://www.latex-project.org/) - typesetting software that can output PDF files.

The print templates use a number of LaTeX packages that a minimal install (e.g., **TinyTeX**) may not include.
Before building PDF, the script checks that the packages your book needs are installed.
With TeX Live (including MacTeX and TinyTeX), it stops and shows the `tlmgr install` command for any that are missing.
With MiKTeX, it shows a warning instead, since MiKTeX can install missing packages during the build.

### PowerShell 7
[PowerShell 7](https://github.com/PowerShell/PowerShell) (`pwsh`) - runs the build scripts.
On macOS use `brew install --cask powershell`.
On Linux install it with your package manager (refer to the [install docs](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-linux)).
Verify with `pwsh --version`.

### EPUBCheck (optional)
[EPUBCheck](https://www.w3.org/publishing/epubcheck/) - if installed (`epubcheck` on the PATH), the build will validate the generated ePub files and report any problems.
If it isn't installed, this check is skipped.

### Ghostscript (optional)
[Ghostscript](https://ghostscript.com/) - if installed (`gs` on Linux/macOS, `gswin64c` on Windows), the build will check the print PDF for an odd page count and fonts that are not embedded.
If it isn't installed, these checks are skipped.

### Fiction Publisher
Git clone the [Fiction Publisher](https://github.com/Blake-Madden/Fiction-Publisher) repo.

`git clone https://github.com/Blake-Madden/Fiction-Publisher`

