# Reviewing the Auburn Wastemobile notice

**Working drafts for language and accessibility review.** These two
files are separate from the household ZIP. No county representative
or local language reviewer has approved them. The [source review](../architecture/king-county-cleanout.md#the-other-language-pages)
records what appeared in each listing on December 29 and 30, 2026.
Reopen the pages before relying on that observation.

## A five-minute rehearsal

A family is packing up a garage. Someone remembers the Auburn
Wastemobile at the mall and plans to go on Sunday. A helper can
read English. The family would like to ask questions in another
language.

1. Open the HTML file offline. Find your language without help.
   Tell the helper which service closed and whether the notice
   tells you that a different site will accept your item.
2. Point to the phone hours. Explain whether they tell you when
   you can drive in. Identify the holiday exception. Do not place
   a call in this exercise.
3. Show the helper how to ask for an interpreter. Ask about your
   item, the right entrance and the time to visit. A person who
   reads Traditional Chinese might prefer a language other than
   either spoken example. Ask what they would say.
4. Return to the language list, switch languages and go back.
   Repeat the exercise with just the text file. Try selecting one
   section to copy. Keep its draft label, date and source.
5. Ask what felt unclear or disrespectful. Record the language,
   phrase and a suggested replacement. Omit names, addresses and
   details about anyone's household.

The [county directory](https://kingcounty.gov/en/dept/dnrp/waste-services/hazardous-waste-program/household/disposal-facilities)
says the Auburn Wastemobile closed permanently. The hours here
belong to the hazardous waste help line. A caller should confirm
item acceptance, the entrance and visit hours before going to
Algona. The notice gives no drop-off address, route or assurance
of service. Verify this interpretation with a fluent local reader
in each language and check it against the current county guidance.

## On a phone or in print

Try a narrow screen with large text, dark colors, a keyboard and a
screen reader. Check pronunciation, line breaks, script and focus
after each jump. The heading and help number should be easy to find.
Confirm the dialer destination without connecting. Only following
the official link needs a web connection.

With styles available, preview the selected article in print.
Check the warning, local and English wording, draft label, help
number and full source. With styles disabled the document contains
all 13 articles. Preview before printing. If letters turn into boxes
or a font substitution changes their meaning, switch readers and
have the affected line checked. A passing glyph test on one Mac
does not establish correct reading order or letter forms elsewhere.

## Rebuild and check

Use Node 24 or later at the root of the repository. Choose a fresh
folder. The writer refuses to replace either file. The check reads
existing drafts without changing them.

```sh
node kit/build-notice.mjs output/review
node kit/build-notice.mjs --check output/review
node --test --test-concurrency=1 kit/test/notice.test.mjs
```

The optional [HTML5 check](../../scripts/check-guide-html.py) needs
Python and html5lib 1.1. It checks the guide too. The [Mac check](../../scripts/check-notice-type.swift)
uses Core Text to shape the nonempty fields of the blank text file
in regular and emphasized system fonts, with and without language
tags. It reports missing glyphs and last-resort font substitutions.

```sh
python3 -B scripts/check-guide-html.py --notice output/review
swift -j 1 scripts/check-notice-type.swift "output/review/Auburn Wastemobile - language review.txt"
```

For an edit, compare the [source text](../../kit/src/collectionnotice.mjs)
with the English meaning, the local reader's version and the county
listing. Check the number and URL separately. The [builder](../../kit/build-notice.mjs)
checks the date, number, official destination and a digest of the
ordered draft entries. Review the diff before updating the digest.
Run the eight checks
again, including the rehearsal. Keep the files separate from public
distribution during review.
