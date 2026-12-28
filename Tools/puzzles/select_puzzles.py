# Picks the puzzles for the app out of the Lichess puzzle database (CC0).
# python3 select_puzzles.py lichess_db_puzzle.csv.zst puzzles.csv
import collections, hashlib, io, sys
import chess, zstandard

TOPICS = ['mateIn1', 'mateIn2', 'fork', 'pin', 'skewer', 'sacrifice', 'discoveredAttack', 'endgame']
KEEP = TOPICS + ['mateIn3', 'middlegame', 'opening', 'promotion', 'hangingPiece', 'deflection', 'trappedPiece']
# Puzzles per 100 rating points, with every topic taking its turn.
def wanted(r): return 1100 if 800 <= r < 1600 else 800 if 600 <= r < 2000 else 350

def good(fen, moves, themes):
    b = chess.Board(fen)
    if not b.is_valid() or len(moves) % 2 or not 2 <= len(moves) <= 8: return False
    for m in moves:
        m = chess.Move.from_uci(m)
        if m not in b.legal_moves: return False
        b.push(m)
    mate = {'mateIn1': 2, 'mateIn2': 4, 'mateIn3': 6}
    for t, n in mate.items():
        if t in themes and (len(moves) != n or not b.is_checkmate()): return False
    return True

def main(source, target):
    pool = collections.defaultdict(list); total = 0
    lines = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(open(source, 'rb')), encoding='utf8')
    next(lines)
    for line in lines:
        total += 1
        f = line.split(',')
        r = int(f[3])
        if int(f[5]) < 92 or int(f[6]) < 1000 or int(f[4]) > 85 or not 400 <= r < 2500: continue
        themes = f[7].split()
        topics = [t for t in TOPICS if t in themes]
        if topics: pool[r // 100].append((f[0], f[1], f[2].split(), r, themes, topics))
    print('all', total, 'candidates', sum(map(len, pool.values())))
    out, bad = [], 0
    for b in sorted(pool):
        # A steady shuffle, so that a second run picks the same puzzles.
        rows = sorted(pool[b], key=lambda x: hashlib.md5(x[0].encode()).digest())
        lists = {t: iter([x for x in rows if t in x[5]]) for t in TOPICS}
        taken, seen = 0, set()
        while taken < wanted(b * 100) and lists:
            for t in list(lists):
                for x in lists[t]:
                    if x[0] in seen: continue
                    seen.add(x[0])
                    if not good(x[1], x[2], x[4]): bad += 1; continue
                    out.append(x); taken += 1; break
                else: del lists[t]
    out.sort(key=lambda x: (x[3], x[0]))
    with open(target, 'w') as w:
        w.write('id,fen,moves,rating,themes\n')
        for i, fen, m, r, th, _ in out:
            w.write(f"{i},{fen},{' '.join(m)},{r},{' '.join(t for t in th if t in KEEP)}\n")
    print('chosen', len(out), 'rejected', bad)
    print(collections.Counter(t for x in out for t in x[5]))
    print(sorted(collections.Counter(x[3] // 100 for x in out).items()))
main(*sys.argv[1:])
