"""Content and delivery checks. Keep host notes free of intake and outreach."""
from collections import Counter
from io import BytesIO
from zipfile import ZipFile
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from pilot import facilitator as host
from test_community_material import Inventory


class TestFacilitator(unittest.TestCase):
    def test_same_amounts_and_moments_on_paper_and_on_the_phone(self):
        content = host.html()
        start = 0
        for span in host.TIMES:
            a, b = [int(n) for n in span.split("–")]
            self.assertEqual(a, start)
            self.assertGreater(b, a)
            start = b
        self.assertEqual(start, 12)
        for guide, handout in host.GUIDES:
            text = host.plain(guide, handout)
            article = content.split('<article id="' + handout["lang"] + '"')[1].split("</article>")[0]
            words = Inventory()
            words.feed("<article id='t' lang='en'>" + article.split(">", 1)[1] + "</article>")
            on_phone = " ".join(" ".join(words.body).split())
            self.assertEqual(article.count('class="scene"'), 7)
            for segment in [*handout["lines"], guide["intro"], guide["date"], guide["short"], guide["quick"],
                            "Tacoma", "Portland", "$100", "$800", "$240", "UTC", "FMCSA",
                            *[phone for _, phone in host.sheet.CONTACTS],
                            *[value for row in host.sequence(guide) for value in row]]:
                self.assertIn(segment, text)
                self.assertIn(segment, on_phone)
            self.assertNotIn("$1,040", text)
            self.assertNotIn("Homer", text)
            self.assertNotIn("@", text)
            self.assertIn("Chinese" if handout["lang"] == "en" else "chino tradicional", text)

    def test_language_practice_and_number_check_stay_with_the_host(self):
        content = host.html()
        for guide, handout in host.GUIDES:
            text = host.plain(guide, handout)
            article = content.split('<article id="' + handout["lang"] + '"')[1].split("</article>")[0]
            reader = Inventory()
            reader.feed('<article id="trial" ' + article + "</article>")
            for data in ["".join(reader.body), text]:
                self.assertIn(guide["phone_check"], data)
                self.assertIn(guide["language"], data)
                self.assertIn("Before Hiring a Mover", data)
                self.assertEqual(data.count("Spanish interpreter, please"), 1)
                self.assertIn("1-888-333-9882", data)
                self.assertNotIn("562-6150", data)
            self.assertIn("without calling" if handout["lang"] == "en" else "sin llamar", guide["language"])
            self.assertNotIn("Spanish interpreter, please", " ".join(handout["lines"]))

    def test_mark_the_two_english_phrases_for_spanish_readers(self):
        article = host.html().split('<article id="es"')[1].split("</article>")[0]
        for words in ("Before Hiring a Mover", "Spanish interpreter, please"):
            self.assertEqual(article.count(f'<span lang="en">{words}</span>'), 1)
        self.assertEqual(host.contact_note('<b>Hello & hi</b>', "es"), "&lt;b&gt;Hello &amp; hi&lt;/b&gt;")

    def test_only_deliberate_official_links_and_language_choices(self):
        content = host.html()
        doc = Inventory()
        doc.feed(content)
        self.assertFalse(doc.disallowed)
        self.assertFalse({"script", "input", "form", "iframe", "img", "link", "video", "object"} & doc.tags.keys())
        self.assertIn("default-src 'none'", content)
        self.assertIn("telephone=no", content)
        self.assertEqual(doc.languages, {"en": "en", "es": "es"})
        urls = [*host.RESOURCES, *[host.sheet.urls(i)[0] for i in range(2)]]
        self.assertEqual(doc.links, Counter(urls + urls + ["#en", "#es"]))
        for url in urls:
            if url in {host.WA_AD, host.WA_SCOPE}:
                self.assertIn(url, {"https://app.leg.wa.gov/RCW/default.aspx?cite=81.80.357",
                                    "https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-181"})
            else:
                self.assertRegex(url, "^https://www[.](utc[.]wa[.]gov|fmcsa[.]dot[.]gov)/")
        self.assertNotIn("tel:", content)

    def test_review_zip_keeps_outreach_and_owner_files_out(self):
        sample = b"placeholder for the print render"
        large = b"two pages per language"
        packet = host.review_file(sample, large)
        self.assertEqual(packet, host.review_file(sample, large))
        with ZipFile(BytesIO(packet), "r") as archive:
            self.assertIsNone(archive.testzip())
            expected = {
                "Start here - Inicio.txt", "Participant/" + host.sheet.PDF_NAME,
                "Participant/" + host.sheet.LARGE_NAME, "Participant/" + host.sheet.WEB_NAME, "Host/" + host.WEB,
                "Participant/Practice-es.txt", "Participant/Practice-en.txt", "Host/Host-es.txt", "Host/Host-en.txt",
            }
            self.assertEqual(expected, set(archive.namelist()))
            self.assertEqual(len(expected), len(archive.namelist()))
            self.assertEqual(archive.read("Participant/" + host.sheet.PDF_NAME), sample)
            self.assertEqual(archive.read("Participant/" + host.sheet.LARGE_NAME), large)
            cover = archive.read("Start here - Inicio.txt").decode()
            for word in ["pages 1–2", "3–4 for Spanish", "páginas 3–4 en", "páginas 1–2 en", "18 points", "18 puntos"]:
                self.assertIn(word, cover)
            self.assertEqual(archive.read("Host/" + host.WEB).decode(), host.html())
            self.assertEqual(archive.read("Participant/" + host.sheet.WEB_NAME).decode(), host.sheet.web())
            for name in archive.namelist():
                self.assertFalse(name.startswith("/"))
                self.assertNotIn("..", Path(name).parts)
                for private in (b"Outreach@", b"[Sender", b"info@solid-ground", b"TestFlight", b"mailto:"):
                    self.assertNotIn(private, archive.read(name))

    def test_incomplete_steps_or_sources_never_truncate_a_language(self):
        for guide, sheet in host.GUIDES:
            for field in ("steps", "sources"):
                for changed in (guide[field][:-1], guide[field] + guide[field][-1:]):
                    for render in (host.web_part, host.plain):
                        with self.subTest(lang=sheet["lang"], key=field), self.assertRaises(ValueError):
                            render(guide | {field: changed}, sheet)

    def test_no_extra_files_and_no_overwrite(self):
        with TemporaryDirectory() as folder:
            root = Path(folder) / "Host"
            host.pack(root)
            self.assertEqual({f.name for f in root.iterdir()}, {host.WEB, "Host-en.txt", "Host-es.txt"})
            self.assertEqual((root / host.WEB).read_text(), host.html())
            for guide, data in host.GUIDES:
                self.assertEqual((root / ("Host-" + data["lang"] + ".txt")).read_text(), host.plain(guide, data))
            with self.assertRaises(FileExistsError):
                host.pack(root)

    def test_practice_callback_preserves_every_reply_in_both_host_formats(self):
        for guide, page in host.GUIDES:
            en = page["lang"] == "en"
            spoken = host.plain(guide, page)
            web = host.web_part(guide, page)
            block = web.split('class="callback"', 1)[1].split("</section>", 1)[0]
            html = Inventory()
            html.feed("<section>" + block.split(">", 1)[1] + "</section>")
            script = " ".join(" ".join(html.body).split())
            self.assertEqual(html.links, Counter())
            self.assertFalse(html.disallowed)
            self.assertEqual(html.tags["dt"], 3)
            self.assertEqual(html.tags["dd"], 3)
            self.assertNotRegex(script, r"[0-9]{3,}|@|https?://|tel:")
            self.assertEqual(len(guide["calls"]), 3)
            self.assertLess(max(len(" ".join(row).split()) for row in guide["calls"]), 65)
            for medium in [spoken, script]:
                for text in (guide["call"], guide["ask"], guide["choose"],
                             *(line for pair in guide["calls"] for line in pair)):
                    self.assertIn(text, medium)
                for phrase in (["without dialing", "No answer", "didn’t send", "can’t confirm", "pay", "safe"]
                               if en else ["sin marcar", "Nadie contesta", "No mandamos", "no podemos confirmar",
                                           "pago", "salvo"]):
                    self.assertIn(phrase, medium)
            for medium in [spoken, web]:
                self.assertLess(medium.index("3–5 min"), medium.index(guide["call"]))
                self.assertLess(medium.index(guide["call"]), medium.index("5–7 min"))
                self.assertEqual(medium.count(guide["call"]), 1)
            self.assertNotIn(guide["call"], host.sheet.text_sheet(page))

    def test_optional_comparison_has_no_live_details_and_stays_after_the_timed_session(self):
        for guide, page in host.GUIDES:
            en = page["lang"] == "en"
            spoken = host.plain(guide, page)
            article = host.web_part(guide, page)
            start = article.index('<section class="extra">')
            block = article[start:article.index('<section class="quiz">', start)]
            doc = Inventory()
            doc.feed(block)
            self.assertFalse(doc.disallowed)
            self.assertFalse(doc.links)
            self.assertEqual(doc.tags["h3"], 2)
            self.assertEqual(len(guide["changes"]), 2)
            phone = " ".join(" ".join(doc.body).split())
            paper = spoken.split("11–12 min")[1]
            paper = paper[paper.index(guide["extra"]):paper.index(guide["private"])]
            for text in (phone, paper):
                self.assertNotRegex(text, r"[0-9]{3,}|@|https?://|tel:")
                for segment in [guide["extra"], guide["setup"],
                                *(word for row in guide["changes"] for word in row)]:
                    self.assertEqual(text.count(segment), 1)
                self.assertEqual([part for part in text.replace(".", "").replace("?", "").split()
                                  if part.isdigit()], ["24", "42", "42"])
                for phrase in (["official listing", "physical address", "owns or rents", "without transport", "UTC"]
                               if en else ["registro oficial", "dirección física", "cliente lo alquila",
                                           "sin transportar", "UTC"]):
                    self.assertIn(phrase, text)
            self.assertLess(article.index("11–12 min"), start)
            self.assertNotIn(guide["extra"], host.sheet.text_sheet(page))
            for link in (host.WA_AD, host.WA_SCOPE, host.FM_FIND):
                self.assertEqual(article.count('href="' + link + '"'), 1)
                self.assertEqual(spoken.count(link), 1)

    def test_private_review_cover_invites_a_specific_language_check_without_contact_or_cases(self):
        english, spanish = host.COVER.split("ESPAÑOL")
        for side in [english, spanish]:
            self.assertIn("$240", side)
            self.assertIn("$100", side)
            self.assertIn("3–5", side)
            self.assertNotRegex(side, r"@|https?://|tel:|[0-9]{5}|Homer")
        self.assertIn("No personal stories", english)
        self.assertIn("Sin historias personales", spanish)
