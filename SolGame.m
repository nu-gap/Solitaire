/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import "SolGame.h"

/* SplitMix64: a small, well-mixed generator, so a deal number always
   produces the same shuffle on every machine. */
static uint64_t SolNext(uint64_t *s)
{
  uint64_t z = (*s += 0x9E3779B97F4A7C15ULL);
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
  return z ^ (z >> 31);
}

@implementation SolGame
{
  SolState _s;
  NSMutableArray *_undo;
  NSMutableArray *_redo;
}

- (instancetype)initWithDeal:(unsigned)deal drawCount:(int)draw scoring:(BOOL)scoring
{
  if ((self = [super init]) == nil)
    return nil;
  _deal = deal;
  _drawCount = (draw == 3) ? 3 : 1;
  _scoring = scoring;
  _undo = [NSMutableArray array];
  _redo = [NSMutableArray array];
  memset(&_s, 0, sizeof(_s));

  unsigned char deck[52];
  for (int i = 0; i < 52; i++)
    deck[i] = i;
  uint64_t seed = 0x5011A1E5ULL ^ ((uint64_t)deal << 20) ^ deal;
  for (int i = 51; i > 0; i--)
    {
      int j = (int)(SolNext(&seed) % (uint64_t)(i + 1));
      unsigned char t = deck[i]; deck[i] = deck[j]; deck[j] = t;
    }

  int k = 0;
  for (int row = 0; row < 7; row++)
    for (int col = row; col < 7; col++)
      {
        SolPile *t = &_s.p[SolTab0 + col];
        t->c[t->n++] = deck[k++] | (col == row ? SolFaceUp : 0);
      }
  SolPile *stock = &_s.p[SolStock];
  while (k < 52)
    stock->c[stock->n++] = deck[k++];
  return self;
}

- (instancetype)initWithArchive:(NSDictionary *)a
{
  if ((self = [super init]) == nil)
    return nil;
  NSData *d = [a objectForKey:@"State"];
  if (![d isKindOfClass:[NSData class]] || [d length] != sizeof(SolState))
    return nil;
  _deal = [[a objectForKey:@"Deal"] unsignedIntValue];
  _drawCount = [[a objectForKey:@"Draw"] intValue] == 3 ? 3 : 1;
  _scoring = [[a objectForKey:@"Scoring"] boolValue];
  memcpy(&_s, [d bytes], sizeof(SolState));
  _undo = [NSMutableArray array];
  _redo = [NSMutableArray array];
  for (NSData *u in [a objectForKey:@"Undo"])
    if ([u isKindOfClass:[NSData class]] && [u length] == sizeof(SolState))
      [_undo addObject:u];
  for (NSData *r in [a objectForKey:@"Redo"])
    if ([r isKindOfClass:[NSData class]] && [r length] == sizeof(SolState))
      [_redo addObject:r];
  return self;
}

- (NSDictionary *)archive
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
    [NSNumber numberWithUnsignedInt:_deal], @"Deal",
    [NSNumber numberWithInt:_drawCount], @"Draw",
    [NSNumber numberWithBool:_scoring], @"Scoring",
    [NSData dataWithBytes:&_s length:sizeof(_s)], @"State",
    [_undo copy], @"Undo",
    [_redo copy], @"Redo",
    nil];
}

- (SolState *)state
{
  return &_s;
}

#pragma mark Rules

static BOOL SolRunIsValid(SolPile *p, int idx)
{
  for (int i = idx; i < p->n; i++)
    {
      if (!SolIsUp(p->c[i]))
        return NO;
      if (i > idx)
        {
          int a = p->c[i - 1], b = p->c[i];
          if (SolIsRed(a) == SolIsRed(b) || SolRank(a) != SolRank(b) + 1)
            return NO;
        }
    }
  return YES;
}

static BOOL SolStateCanMove(SolState *s, int src, int idx, int dst)
{
  if (src == dst || src < 0 || dst < 0 || src >= SolPileCount || dst >= SolPileCount)
    return NO;
  if (src == SolStock || dst == SolStock || dst == SolWaste)
    return NO;
  SolPile *from = &s->p[src];
  if (idx < 0 || idx >= from->n)
    return NO;
  int card = from->c[idx];
  int count = from->n - idx;
  if (!SolIsUp(card))
    return NO;
  if (!SolIsTab(src) && count != 1)
    return NO;
  if (SolIsTab(src) && !SolRunIsValid(from, idx))
    return NO;

  SolPile *to = &s->p[dst];
  if (SolIsFound(dst))
    {
      if (count != 1)
        return NO;
      if (to->n == 0)
        return SolRank(card) == 1;
      int top = to->c[to->n - 1];
      return SolSuit(top) == SolSuit(card) && SolRank(card) == SolRank(top) + 1;
    }
  if (to->n == 0)
    return SolRank(card) == 13;
  int top = to->c[to->n - 1];
  return SolIsUp(top) && SolIsRed(top) != SolIsRed(card)
    && SolRank(top) == SolRank(card) + 1;
}

static int SolStateFoundationFor(SolState *s, int src)
{
  SolPile *from = &s->p[src];
  if (from->n == 0 || src == SolStock || SolIsFound(src))
    return -1;
  for (int f = SolFound0; f < SolTab0; f++)
    if (SolStateCanMove(s, src, from->n - 1, f))
      return f;
  return -1;
}

static void SolAddScore(SolState *s, BOOL scoring, int delta)
{
  if (!scoring)
    return;
  s->score += delta;
  if (s->score < 0)
    s->score = 0;
}

/* Moves cards and turns up a newly exposed tableau card. */
static void SolStateMove(SolState *s, BOOL scoring, int src, int idx, int dst)
{
  SolPile *from = &s->p[src], *to = &s->p[dst];
  int count = from->n - idx;
  for (int i = 0; i < count; i++)
    to->c[to->n++] = from->c[idx + i];
  from->n = idx;

  if (src == SolWaste && SolIsTab(dst))
    SolAddScore(s, scoring, 5);
  else if (SolIsFound(dst) && !SolIsFound(src))
    SolAddScore(s, scoring, 10);
  else if (SolIsFound(src) && SolIsTab(dst))
    SolAddScore(s, scoring, -15);

  if (SolIsTab(src) && from->n > 0 && !SolIsUp(from->c[from->n - 1]))
    {
      from->c[from->n - 1] |= SolFaceUp;
      SolAddScore(s, scoring, 5);
    }
}

static BOOL SolStateDraw(SolState *s, int drawCount, BOOL scoring, BOOL penalty)
{
  SolPile *stock = &s->p[SolStock], *waste = &s->p[SolWaste];
  if (stock->n > 0)
    {
      int k = drawCount < stock->n ? drawCount : stock->n;
      for (int i = 0; i < k; i++)
        waste->c[waste->n++] = stock->c[--stock->n] | SolFaceUp;
      return YES;
    }
  if (waste->n == 0)
    return NO;
  while (waste->n > 0)
    stock->c[stock->n++] = waste->c[--waste->n] & ~SolFaceUp;
  s->recycles++;
  if (penalty)
    SolAddScore(s, scoring, drawCount == 3 ? -20 : -100);
  return YES;
}

static int SolFoundationRank(SolState *s, int suit)
{
  for (int f = SolFound0; f < SolTab0; f++)
    {
      SolPile *p = &s->p[f];
      if (p->n > 0 && SolSuit(p->c[0]) == suit)
        return p->n;
    }
  return 0;
}

static BOOL SolStateIsWon(SolState *s)
{
  int n = 0;
  for (int f = SolFound0; f < SolTab0; f++)
    n += s->p[f].n;
  return n == 52;
}

- (BOOL)canMoveFrom:(int)src index:(int)idx to:(int)dst
{
  return SolStateCanMove(&_s, src, idx, dst);
}

- (int)foundationForPile:(int)src
{
  return SolStateFoundationFor(&_s, src);
}

#pragma mark User actions

- (void)pushUndo
{
  [_undo addObject:[NSData dataWithBytes:&_s length:sizeof(_s)]];
  [_redo removeAllObjects];
}

- (BOOL)moveFrom:(int)src index:(int)idx to:(int)dst
{
  if (!SolStateCanMove(&_s, src, idx, dst))
    return NO;
  [self pushUndo];
  SolStateMove(&_s, _scoring, src, idx, dst);
  _s.moves++;
  return YES;
}

- (BOOL)sendToFoundation:(int)src
{
  int f = SolStateFoundationFor(&_s, src);
  if (f < 0)
    return NO;
  return [self moveFrom:src index:_s.p[src].n - 1 to:f];
}

- (BOOL)drawFromStock
{
  if (_s.p[SolStock].n == 0 && _s.p[SolWaste].n == 0)
    return NO;
  [self pushUndo];
  SolStateDraw(&_s, _drawCount, _scoring, YES);
  _s.moves++;
  return YES;
}

#pragma mark Automatic moves

/* A card is safe to put up when nothing could still need it in the
   tableau: aces and twos always, otherwise when both foundations of the
   other colour are at most one rank below it. */
- (BOOL)performSafeMove
{
  int sources[8] = { SolWaste, SolTab0, SolTab0 + 1, SolTab0 + 2, SolTab0 + 3,
                     SolTab0 + 4, SolTab0 + 5, SolTab0 + 6 };
  for (int i = 0; i < 8; i++)
    {
      int src = sources[i];
      int f = SolStateFoundationFor(&_s, src);
      if (f < 0)
        continue;
      int card = _s.p[src].c[_s.p[src].n - 1];
      int r = SolRank(card);
      BOOL safe = (r <= 2);
      if (!safe)
        {
          int o1 = SolIsRed(card) ? 0 : 1, o2 = SolIsRed(card) ? 3 : 2;
          safe = SolFoundationRank(&_s, o1) >= r - 1
            && SolFoundationRank(&_s, o2) >= r - 1;
        }
      if (safe)
        {
          SolStateMove(&_s, _scoring, src, _s.p[src].n - 1, f);
          return YES;
        }
    }
  return NO;
}

static BOOL SolStateFinishStep(SolState *s, int drawCount, BOOL scoring)
{
  int f = SolStateFoundationFor(s, SolWaste);
  if (f >= 0)
    {
      SolStateMove(s, scoring, SolWaste, s->p[SolWaste].n - 1, f);
      return YES;
    }
  /* Put up the lowest available tableau card first, so it looks tidy. */
  int best = -1, bestRank = 99;
  for (int t = SolTab0; t < SolPileCount; t++)
    if (SolStateFoundationFor(s, t) >= 0)
      {
        int r = SolRank(s->p[t].c[s->p[t].n - 1]);
        if (r < bestRank)
          {
            bestRank = r;
            best = t;
          }
      }
  if (best >= 0)
    {
      SolStateMove(s, scoring, best, s->p[best].n - 1, SolStateFoundationFor(s, best));
      return YES;
    }
  return SolStateDraw(s, drawCount, scoring, NO);
}

- (BOOL)canAutoFinish
{
  if (SolStateIsWon(&_s))
    return NO;
  for (int t = SolTab0; t < SolPileCount; t++)
    for (int i = 0; i < _s.p[t].n; i++)
      if (!SolIsUp(_s.p[t].c[i]))
        return NO;
  SolState sim = _s;
  for (int step = 0; step < 2000; step++)
    {
      if (SolStateIsWon(&sim))
        return YES;
      if (!SolStateFinishStep(&sim, _drawCount, NO))
        return NO;
    }
  return NO;
}

- (BOOL)performFinishStep
{
  return SolStateFinishStep(&_s, _drawCount, _scoring);
}

- (BOOL)isWon
{
  return SolStateIsWon(&_s);
}

- (BOOL)hasStarted
{
  return _s.moves > 0;
}

#pragma mark Hint

- (BOOL)findHintSource:(int *)src index:(int *)idx target:(int *)dst
{
  /* 1. Anything that can go up to a foundation. */
  for (int p = SolWaste; p < SolPileCount; p++)
    {
      if (SolIsFound(p))
        continue;
      int f = SolStateFoundationFor(&_s, p);
      if (f >= 0)
        {
          *src = p; *idx = _s.p[p].n - 1; *dst = f;
          return YES;
        }
    }
  /* 2. Tableau runs that turn up a card or empty a column usefully. */
  for (int t = SolTab0; t < SolPileCount; t++)
    {
      SolPile *col = &_s.p[t];
      int first = -1;
      for (int i = 0; i < col->n; i++)
        if (SolIsUp(col->c[i]))
          {
            first = i;
            break;
          }
      if (first < 0)
        continue;
      for (int d = SolTab0; d < SolPileCount; d++)
        {
          if (!SolStateCanMove(&_s, t, first, d))
            continue;
          if (first == 0 && _s.p[d].n == 0)
            continue;     /* a king moving between empty columns */
          *src = t; *idx = first; *dst = d;
          return YES;
        }
    }
  /* 3. The waste card onto the tableau. */
  SolPile *waste = &_s.p[SolWaste];
  if (waste->n > 0)
    for (int d = SolTab0; d < SolPileCount; d++)
      if (SolStateCanMove(&_s, SolWaste, waste->n - 1, d))
        {
          *src = SolWaste; *idx = waste->n - 1; *dst = d;
          return YES;
        }
  /* 4. Otherwise turn the stock. */
  if (_s.p[SolStock].n > 0 || waste->n > 0)
    {
      *src = SolStock; *idx = _s.p[SolStock].n - 1; *dst = -1;
      return YES;
    }
  return NO;
}

#pragma mark Undo

- (BOOL)canUndo
{
  return [_undo count] > 0 && !SolStateIsWon(&_s);
}

- (BOOL)canRedo
{
  return [_redo count] > 0;
}

- (void)undo
{
  if (![self canUndo])
    return;
  [_redo addObject:[NSData dataWithBytes:&_s length:sizeof(_s)]];
  memcpy(&_s, [[_undo lastObject] bytes], sizeof(_s));
  [_undo removeLastObject];
}

- (void)redo
{
  if (![self canRedo])
    return;
  [_undo addObject:[NSData dataWithBytes:&_s length:sizeof(_s)]];
  memcpy(&_s, [[_redo lastObject] bytes], sizeof(_s));
  [_redo removeLastObject];
}

@end
