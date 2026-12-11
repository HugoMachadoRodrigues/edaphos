-- Remove the anchor bookmarks pandoc emits for every heading/figure/table.
-- A submitted manuscript should have a clean body; the bookmarks show up as stray fields
-- in Word and serve no purpose in a submitted document.
function Header(el) el.identifier = ""; el.attributes = {}; return el end
-- #refs is kept: citeproc runs after this filter and places the bibliography
-- in the div with that id; without it the list falls to the end of the file.
function Div(el) if el.identifier and el.identifier ~= "" and el.identifier ~= "refs" then el.identifier = "" end; return el end
function Span(el) if el.identifier and el.identifier ~= "" then el.identifier = "" end; return el end
function Table(el) el.identifier = ""; return el end
function Figure(el) el.identifier = ""; return el end
