#!/usr/bin/env python3
"""Draw the four schematic figures used in README.md and the track guides.

Usage (from anywhere; Python >= 3.9, standard library only):
    python docs/figures/make_figures.py

Writes overview.svg, gwas.svg, rvat.svg and prs.svg next to this script.

Shared visual language
    teal = GWAS, orange = RVAT, plum = PRS, navy = GEL environment and AggV3 data
    solid box = Nextflow workflow, dashed box = interactive script
    G badge = reads AggV3 genotype or variant files directly
These are schematics: no figure shows real data. The PRS example is made up.
"""

from pathlib import Path

HERE = Path(__file__).resolve().parent

INK, SOFT, PAPER = '#2B3A55', '#5B6785', '#FFFDF9'
GWAS, RVAT, PRS = ('#1F6F78', '#E4F1F1'), ('#B5562B', '#FBEDE2'), ('#7A4B7F', '#F3EAF4')
WIDTH = 1200
IN_X, STEP_X, OUT_X = 48, 236, 1000     # left edges of the three columns
MINUS = '\u2212'


class Figure:
    """Small SVG canvas with the shapes shared by all figures."""

    def __init__(self, height, title):
        self.h, self.out = height, []
        self.raw(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH} {height}" '
                 f'font-family="Helvetica, Arial, sans-serif" role="img"><title>{title}</title><defs>')
        for colour in (GWAS[0], RVAT[0], PRS[0], INK):
            self.raw(f'<marker id="m{colour[1:]}" viewBox="0 0 10 10" refX="8.5" refY="5" markerWidth="5" '
                     f'markerHeight="5" orient="auto"><path d="M0 0L10 5L0 10z" fill="{colour}"/></marker>')
        self.raw('</defs>')
        self.raw(f'<rect width="{WIDTH}" height="{height}" rx="18" fill="{PAPER}"/>')

    def raw(self, item):
        self.out.append(item)

    def save(self, name):
        (HERE / name).write_text('\n'.join(self.out + ['</svg>']) + '\n', encoding='utf-8')
        print('wrote', name)

    # ---- primitives ---------------------------------------------------------

    def text(self, x, y, value, size=14.5, colour=INK, bold=False, anchor='start'):
        value = value.replace('&', '&amp;').replace('<', '&lt;')
        weight = ' font-weight="700"' if bold else ''
        self.raw(f'<text x="{x}" y="{y}" font-size="{size}" fill="{colour}"{weight} '
                 f'text-anchor="{anchor}">{value}</text>')

    def lines(self, x, y, values, size=14.5, colour=INK, bold=False, gap=20):
        for k, value in enumerate(values):
            self.text(x, y + k * gap, value, size, colour, bold)

    def rect(self, x, y, w, h, fill, rx=12, stroke=None, dashed=False):
        line = f' stroke="{stroke}" stroke-width="2"' if stroke else ''
        dash = ' stroke-dasharray="6 4"' if dashed else ''
        self.raw(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}"{line}{dash}/>')

    def arrow(self, x1, y1, x2, y2, colour, width=2):
        self.raw(f'<path d="M{x1} {y1}L{x2} {y2}" stroke="{colour}" stroke-width="{width}" fill="none" '
                 f'marker-end="url(#m{colour[1:]})"/>')

    def path(self, d, colour, width=2):
        self.raw(f'<path d="{d}" stroke="{colour}" stroke-width="{width}" fill="none"/>')

    def dot(self, x, y, r, fill, stroke=None):
        line = f' stroke="{stroke}" stroke-width="2"' if stroke else ''
        self.raw(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}"{line}/>')

    # ---- shared elements ----------------------------------------------------

    def badge(self, x, y):
        self.dot(x, y, 10, INK)
        self.text(x, y + 4.5, 'G', 12.5, PAPER, True, 'middle')

    def frame(self, left, right, letter=None, colour=None):
        """Navy frame and title bar; optional track letter."""
        w, h = WIDTH, self.h
        self.raw(f'<rect x="14" y="14" width="{w-28}" height="{h-28}" rx="14" fill="none" '
                 f'stroke="{INK}" stroke-width="2"/>')
        self.raw(f'<path d="M14 62V28a14 14 0 0 1 14-14H{w-28}a14 14 0 0 1 14 14V62z" fill="{INK}"/>')
        x = 36
        if letter:
            self.dot(52, 38, 14, colour[1])
            self.text(52, 44, letter, 16, colour[0], True, 'middle')
            x = 78
        self.text(x, 44, left, 19, PAPER, True)
        self.text(w - 36, 44, right, 15, PAPER, False, 'end')

    def headings(self):
        for x, value in ((IN_X, 'YOU PROVIDE'), (STEP_X, 'STEPS'), (OUT_X, 'YOU GET')):
            self.text(x, 92, value, 13, SOFT, True)

    def box(self, x, y, w, h, number, title, note, colour, auto=True, genotypes=False, badge_note=None):
        self.rect(x, y, w, h, PAPER, 10, colour[0], not auto)
        self.text(x + 12, y + 23, number, 13.5, colour[0], True)
        self.lines(x + 12, y + 46, title, 16, INK, True, 19)
        if note:
            self.text(x + 12, y + h - 13, note, 13, SOFT)
        if genotypes:
            self.badge(x + w - 18, y + 18)
            if badge_note:
                self.text(x + w - 34, y + 23, badge_note, 13, SOFT, False, 'end')

    def chips(self, x, y, items, colour, size=13, gap=8):
        for label, w in items:
            self.rect(x, y, w, 25, colour[1], 12.5)
            self.text(x + w / 2, y + 17, label, size, colour[0], True, 'middle')
            x += w + gap

    def pill(self, x, y, w, label, colour):
        self.rect(x, y, w, 30, colour[0], 15)
        self.text(x + w / 2, y + 20, label, 14.5, PAPER, True, 'middle')

    def legend(self, y, right=None, interactive=True):
        self.badge(58, y - 5)
        self.text(76, y, 'reads AggV3 genotype or variant files directly')
        self.rect(440, y - 16, 34, 21, PAPER, 5, INK)
        self.text(484, y, 'Nextflow workflow')
        if interactive:
            self.rect(668, y - 16, 34, 21, PAPER, 5, INK, True)
            self.text(712, y, 'interactive script')
        if right:
            self.text(WIDTH - 48, y, right, 14.5, INK, True, 'end')


# =============================================================================
# README. Message: three tracks, one link between them
# =============================================================================

def overview():
    f = Figure(800, 'GWAS, RVAT and PRS tracks on GEL CloudOS')
    f.frame('Genomics England CloudOS', 'RE and CloudOS access from Genomics England required')
    f.headings()
    pitch, w = 146, 132
    wide = pitch + w
    x = [STEP_X + i * pitch for i in range(5)]

    def lane(y, letter, name, question, colour, inputs, outputs, note=None):
        f.rect(32, y, WIDTH - 64, 176, colour[1])
        f.dot(60, y + 27, 14, colour[0])
        f.text(60, y + 33, letter, 16, PAPER, True, 'middle')
        f.text(84, y + 33, name, 19, colour[0], True)
        f.text(152, y + 33, question, 15)
        f.lines(IN_X, y + 76, inputs)
        f.lines(OUT_X, y + 92, outputs, 16, colour[0], True, 21)
        if note:
            f.text(OUT_X, y + 134, note, 13.5)
        f.arrow(x[4] + w + 2, y + 107, x[4] + w + 26, y + 107, colour[0])

    y = 108
    lane(y, 'A', 'GWAS', 'Which single variants are associated with the trait?', GWAS,
         ['Phenotype, covariates', 'Sample keep file', 'Site-QC variant lists'], ['Association', 'per variant'])
    steps = [(['Shared QC'], 'common SNPs', True, True),
             (['LD pruning'], 'independent SNPs', True, False),
             (['Step 1', 'genotypes'], 'extract, merge', False, False),
             (['REGENIE', 'Step 1'], 'polygenic model', True, False),
             (['REGENIE', 'Step 2'], 'variant tests', True, True)]
    for i, (title, note, auto, geno) in enumerate(steps):
        f.box(x[i], y + 54, w, 106, f'0{i+1}', title, note, GWAS, auto, geno)
        if i < 4:
            f.arrow(x[i] + w + 1, y + 107, x[i+1] - 2, y + 107, GWAS[0])

    y = 324
    lane(y, 'B', 'RVAT', 'Do rare variants in a gene or region jointly affect the trait?', RVAT,
         ['Same files as A 05', 'Annotation VCFs', 'gnomAD exclusions', 'Region references'],
         ['Association', 'per gene / region'])
    f.box(x[0], y + 54, w, 106, '01', ['VEP', 'annotation'], 'per variant', RVAT)
    f.box(x[1], y + 54, wide, 106, '02', ['Masks: which variants to group'], None, RVAT, False, True, 'cCRE, ncRNA')
    f.chips(x[1] + 12, y + 120, [('coding', 68), ('cCRE', 60), ('ncRNA', 66)], RVAT)
    f.box(x[3], y + 54, wide, 106, '03', ['Set-based tests'], None, RVAT, True, True)
    f.chips(x[3] + 12, y + 120, [('burden', 68), ('SKAT-O', 72), ('ACAT', 60)], RVAT)
    f.arrow(x[0] + w + 1, y + 107, x[1] - 2, y + 107, RVAT[0])
    f.arrow(x[1] + wide + 1, y + 107, x[3] - 2, y + 107, RVAT[0])

    f.arrow(x[3] + 66, 269, x[3] + 66, y + 51, GWAS[0], 3)
    f.pill(x[3] + 80, 289, 186, 'LOCO predictions', GWAS)

    y = 540
    lane(y, 'C', 'PRS', 'What is each participant\u2019s polygenic score?', PRS,
         ['PRS weights', '(through the airlock)', 'Phenotype file'], ['Score', 'per participant'],
         'stays inside GEL')
    f.box(x[0], y + 54, w, 106, 'PREP', ['Check', 'weights'], 'IDs and alleles', PRS)
    f.box(x[1], y + 54, wide, 106, 'EXTRACT', ['Extract weighted variants'], 'one task per chromosome', PRS, True, True)
    f.box(x[3], y + 54, wide, 106, 'SCORE', ['Merge and score'], 'PLINK2 --score, one per weight file', PRS)
    f.arrow(x[0] + w + 1, y + 107, x[1] - 2, y + 107, PRS[0])
    f.arrow(x[1] + wide + 1, y + 107, x[3] - 2, y + 107, PRS[0])

    f.legend(752, 'Only aggregate results leave, via the airlock')
    f.save('overview.svg')


# =============================================================================
# Track A. Message: one variant set models the background, another is tested
# =============================================================================

def gwas():
    f = Figure(584, 'Track A: GWAS with REGENIE')
    f.frame('GWAS', 'Which single variants are associated with the trait?', 'A', GWAS)
    f.headings()
    pitch, w = 186, 168
    x = [STEP_X + i * pitch for i in range(4)]
    right = x[3] + w

    y = 108
    f.rect(32, y, WIDTH - 64, 196, GWAS[1])
    f.text(IN_X, y + 32, 'Model the polygenic background', 17, GWAS[0], True)
    f.text(324, y + 32, 'with common, independent SNPs', 15)
    f.lines(IN_X, y + 76, ['Sample keep file', 'Site-QC variant lists', 'Phenotype', 'Covariates'])
    steps = [('Shared QC', 'keep common SNPs', 'chrN.HQ_common', True, True),
             ('LD pruning', 'keep independent SNPs', 'chrN.LD_pruned.prune.in', True, False),
             ('Step 1 genotypes', 'extract, merge', 'REGENIE.Step1.HQ_pruned', False, False),
             ('REGENIE Step 1', 'fit the model', '\u2026step1_1.loco', True, False)]
    for i, (title, note, output, auto, geno) in enumerate(steps):
        f.box(x[i], y + 54, w, 92, f'0{i+1}', [title], note, GWAS, auto, geno)
        f.text(x[i] + (w / 2 if i < 3 else 50), y + 168, output, 12.5, GWAS[0], False, 'middle')
        if i < 3:
            f.arrow(x[i] + w + 1, y + 100, x[i+1] - 2, y + 100, GWAS[0])
    f.arrow(right + 2, y + 100, OUT_X - 12, y + 100, GWAS[0])
    f.text(OUT_X, y + 98, 'LOCO predictions', 16, GWAS[0], True)
    f.text(OUT_X, y + 119, 'also used by RVAT', 13.5)

    y2 = 344
    f.rect(32, y2, WIDTH - 64, 168, GWAS[1])
    f.text(IN_X, y2 + 32, 'Test every variant', 17, GWAS[0], True)
    f.text(206, y2 + 32, 'that passed site QC, down to a minor allele count of 20', 15)
    f.lines(IN_X, y2 + 76, ['Site-QC variant lists', 'Phenotype', 'Covariates'])
    f.box(x[0], y2 + 54, right - x[0], 96, '05', ['REGENIE Step 2'], None, GWAS, True, True)
    f.text(x[0] + 144, y2 + 100, 'one task per chromosome, in parallel', 13, SOFT)
    f.chips(x[0] + 12, y2 + 114,
            [(f'chr{c}', 52) for c in range(1, 11)] + [('\u2026', 34), ('chr22', 56)], GWAS, 12.5, 6)
    f.arrow(right + 2, y2 + 102, OUT_X - 12, y2 + 102, GWAS[0])
    f.lines(OUT_X, y2 + 98, ['Association', 'per variant'], 16, GWAS[0], True, 21)

    cx = x[3] + 128
    f.arrow(cx, y + 147, cx, y2 + 51, GWAS[0], 3)
    f.pill(cx - 200, 309, 186, 'LOCO predictions', GWAS)

    f.legend(544)
    f.save('gwas.svg')


# =============================================================================
# Track B. Message: one annotation, three region classes, one set of tests
# =============================================================================

def rvat():
    f = Figure(640, 'Track B: rare-variant association tests with REGENIE')
    f.frame('RVAT', 'Do rare variants in a gene or region jointly affect the trait?', 'B', RVAT)
    f.headings()
    f.rect(32, 108, WIDTH - 64, 456, RVAT[1])

    for y, label, items in [(150, 'for 01', ['Annotation VCFs']),
                            (226, 'for 02', ['Region references', 'GERP, JARVIS files']),
                            (322, 'for 03', ['Site-QC variant lists', 'gnomAD exclusions', 'Phenotype',
                                             'Covariates'])]:
        f.text(IN_X, y, label, 13, RVAT[0], True)
        f.lines(IN_X, y + 22, items)

    # 01: annotation, in two parts
    x1, w1 = STEP_X, 138
    f.box(x1, 174, w1, 154, '01', ['Extract VEP', 'annotations'], 'one task per shard', RVAT)
    f.box(x1, 390, w1, 154, '01', ['Merge'], 'one table per chr', RVAT, False)
    f.arrow(x1 + w1 / 2, 329, x1 + w1 / 2, 387, RVAT[0])

    # 02: three region classes
    x2, w2, h2, spine, x3, w3 = 424, 322, 114, 399, 786, 176
    scores = [('CADD', 48), ('GERP', 48), ('JARVIS', 58), ('FUNC_ALL', 78), ('ALL', 36)]
    rows = [(174, 'Protein-coding genes', False,
             [('pLoF_only', 70), ('pLoF_Dmis', 74), ('Missense', 68), ('Synonymous', 80)]),
            (302, 'Melanocyte cCREs', True, scores),
            (430, 'ncRNA and pseudogene exons', True, scores)]
    f.text(x2, 156, 'Choose your region class, then its masks', 15, RVAT[0], True)
    f.path(f'M{x1+w1+1} 467H{spine}', RVAT[0])
    f.path(f'M{spine} {174+57}V{430+57}', RVAT[0])
    for y, title, geno, masks in rows:
        f.box(x2, y, w2, h2, '02', [title], None, RVAT, False, geno)
        f.chips(x2 + 9, y + 74, masks, RVAT, 11.8, 4)
        f.arrow(spine, y + 57, x2 - 2, y + 57, RVAT[0])
        f.arrow(x2 + w2 + 1, y + 57, x3 - 2, y + 57, RVAT[0])

    # 03: association
    f.box(x3, 174, w3, 370, '03', ['Set-based tests'], None, RVAT, True, True)
    f.text(x3 + 12, 262, 'Tests', 13, SOFT)
    f.chips(x3 + 12, 272, [('burden', 68), ('ACAT', 60)], RVAT)
    f.chips(x3 + 12, 303, [('SKAT-O', 72)], RVAT)
    f.text(x3 + 12, 368, 'Allele-frequency limit', 13, SOFT)
    f.chips(x3 + 12, 378, [('1%', 40), ('0.1%', 48), ('0.01%', 54)], RVAT, 12.5, 4)
    f.lines(x3 + 12, 496, ['pilot with one task,', 'then run them all'], 13, SOFT, False, 18)
    f.arrow(x3 + w3 + 2, 359, OUT_X - 12, 359, RVAT[0])
    f.lines(OUT_X, 354, ['Association', 'per gene / region'], 16, RVAT[0], True, 21)

    f.pill(x3 - 14, 76, 204, 'LOCO from GWAS 04', GWAS)
    f.arrow(x3 + w3 / 2, 106, x3 + w3 / 2, 171, GWAS[0], 3)

    f.legend(602)
    f.save('rvat.svg')


# =============================================================================
# Track C. Message: a score is weight times allele count, summed over variants
# =============================================================================

def prs():
    f = Figure(600, 'Track C: polygenic risk scores')
    f.frame('PRS', 'What is each participant\u2019s polygenic score?', 'C', PRS)
    f.headings()
    pitch, w = 249, 228
    x = [STEP_X + i * pitch for i in range(3)]

    y = 108
    f.rect(32, y, WIDTH - 64, 196, PRS[1])
    f.text(IN_X, y + 32, 'One workflow, three stages', 17, PRS[0], True)
    f.text(276, y + 32, 'one score for each weight file', 15)
    for k, cut in enumerate(['5e-8', '5e-7', '5e-6']):
        f.rect(IN_X, y + 54 + k * 31, 132, 25, PAPER, 5, PRS[0])
        f.text(IN_X + 10, y + 71 + k * 31, f'weights p{cut}', 13)
    f.text(IN_X, y + 170, 'Phenotype file')
    f.box(x[0], y + 54, w, 124, 'PREP', ['Check weights', 'and samples'], 'IDs, alleles, expected counts', PRS)
    f.box(x[1], y + 54, w, 124, 'EXTRACT', ['Pull weighted variants'], 'one task per chromosome', PRS, True, True)
    f.chips(x[1] + 12, y + 115, [('chr1', 44), ('chr2', 44), ('\u2026', 32), ('chr22', 52)], PRS, 12.5, 6)
    f.box(x[2], y + 54, w, 124, 'SCORE', ['Merge, score, report QC'], 'PLINK2 --score', PRS)
    for i in range(2):
        f.arrow(x[i] + w + 1, y + 116, x[i+1] - 2, y + 116, PRS[0])
    f.arrow(x[2] + w + 2, y + 116, OUT_X - 12, y + 116, PRS[0])
    f.lines(OUT_X, y + 102, ['Score', 'per participant'], 16, PRS[0], True, 21)
    f.text(OUT_X, y + 145, 'stays inside GEL', 13.5)

    # worked example (made-up numbers)
    y2 = 324
    f.rect(32, y2, WIDTH - 64, 204, PRS[1])
    f.text(IN_X, y2 + 32, 'How one score is made', 17, PRS[0], True)
    f.text(244, y2 + 32, 'one participant, three variants, made-up numbers', 15)
    f.lines(IN_X, y2 + 84, ['Copies of the', 'effect allele'])
    f.text(IN_X, y2 + 142, 'Weight (log-OR)')
    f.text(IN_X, y2 + 182, 'Contribution')
    example = [(2, 0.12), (1, -0.05), (0, 0.30)]
    for i, (copies, weight) in enumerate(example):
        cx = x[0] + 90 + i * 210
        for k in range(2):
            f.dot(cx - 15 + k * 30, y2 + 88, 11, PRS[0] if k < copies else PAPER, PRS[0])
        f.text(cx, y2 + 142, f'\u00d7 {weight:.2f}'.replace('-', MINUS), 16, INK, False, 'middle')
        f.text(cx, y2 + 182, f'{copies * weight:.2f}'.replace('-', MINUS), 17, PRS[0], True, 'middle')
        f.text(cx + 105, y2 + 182, '+' if i < 2 else '=', 17, SOFT, True, 'middle')
    total = sum(copies * weight for copies, weight in example)
    f.rect(940, y2 + 154, 196, 44, PRS[0], 22)
    f.text(1038, y2 + 182, f'score = {total:.2f}', 18, PAPER, True, 'middle')

    f.legend(566, 'Weights enter through the airlock', interactive=False)
    f.save('prs.svg')


if __name__ == '__main__':
    overview()
    gwas()
    rvat()
    prs()
