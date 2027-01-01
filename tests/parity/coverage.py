"""Cross-check the route register and source anchors. No runtime claims."""
import sys
from collections import defaultdict, Counter
from pathlib import Path

here = Path(__file__).resolve().parent
upstream = Path(sys.argv[1])
matrix = here / 'routes.tsv'
header, *entries = matrix.read_text().splitlines()
evidence = defaultdict(list)
for table in sorted(here.glob('*-review.tsv')):
    for line, raw in enumerate(table.read_text().splitlines(), 1):
        route, ref, condition, target, state, finding = raw.split('\t')
        path, number = ref.rsplit(':', 1)
        assert 0 < int(number) <= len((upstream / path).read_text().splitlines()), ref
        assert condition and finding and target and state, (route, ref)
        evidence[route].append((state, f'{table.name}#{line}'))
excluded = {'SettingsAuth', 'SettingsWaitlist', 'ComponentCatalog'}
routes = [row.split('\t') for row in entries]
assert len(routes) == len({row[0] for row in routes}) == 134
assert set(evidence) == {row[0] for row in routes} - excluded
for row in routes:
    if row[0] in excluded:
        assert row[3] == '排除'
        continue
    items = evidence[row[0]]
    row[3] = next(state for state in ('确认差异', '条件受限', '已修待设备', '源码对应')
                  if any(status == state for status, _ in items))
    row[4] = ' '.join(ref for _, ref in items)
result = '\n'.join([header] + ['\t'.join(row) for row in routes]) + '\n'
if '--write' in sys.argv:
    matrix.write_text(result)
assert matrix.read_text() == result, 'route register out of sync'
print(Counter(row[3] for row in routes))
