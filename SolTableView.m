/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import "SolTableView.h"
#import "SolGame.h"
#import "SolCardArt.h"

#define SolAnimTime 0.18

@implementation SolTableView
{
  /* Metrics, recomputed from the bounds. */
  CGFloat _cw, _ch, _gap, _x0, _top, _tabTop, _fanUp, _fanDown, _wasteFan;

  /* Cards in flight: where each started and when. */
  NSRect _animFrom[52];
  NSTimeInterval _animStart[52];
  BOOL _animOn[52];
  NSTimer *_animTimer;

  /* Lifted cards (mouse drag or keyboard hold). */
  int _liftSrc, _liftIdx;
  NSPoint _liftOrigin;       /* top-left of the first lifted card */
  BOOL _liftByKeyboard;
  int _dropTarget;

  /* Mouse tracking. */
  int _downSrc, _downIdx;
  NSPoint _downPoint, _downOffset;
  BOOL _dragging, _ignoreUntilUp;
  int _lastDownPile, _lastDownIdx;
  NSPoint _lastDownPoint;

  /* Hint. */
  int _hintSrc, _hintIdx;

  /* Keyboard focus. */
  int _focusPile, _focusIdx;
  BOOL _focusVisible;

  BOOL _finishing, _wonReported;
}

- (instancetype)initWithFrame:(NSRect)frame
{
  if ((self = [super initWithFrame:frame]) == nil)
    return nil;
  _liftSrc = -1;
  _downSrc = -1;
  _hintSrc = -1;
  _focusPile = -1;
  _dropTarget = -1;
  _lastDownPile = -1;
  _dark = YES;
  _autoSafe = YES;
  _autoFinish = YES;
  return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (void)setGame:(SolGame *)game
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self];
  _game = game;
  memset(_animOn, 0, sizeof(_animOn));
  _liftSrc = -1;
  _downSrc = -1;
  _hintSrc = -1;
  _dropTarget = -1;
  _finishing = NO;
  _wonReported = [game isWon];
  if (_focusPile >= 0)
    [self clampFocus];
  [self setNeedsDisplay:YES];
}

- (void)setDark:(BOOL)d { _dark = d; [self setNeedsDisplay:YES]; }
- (void)setFourColour:(BOOL)f { _fourColour = f; [self setNeedsDisplay:YES]; }
- (void)setBackStyle:(int)s { _backStyle = s; [self setNeedsDisplay:YES]; }

#pragma mark Layout

- (void)updateMetrics
{
  NSRect b = [self bounds];
  CGFloat cw = floor(MIN(b.size.width / 8.66, b.size.height / (1.405 * 4.5)));
  if (cw < 30)
    cw = 30;
  _cw = cw;
  _ch = floor(cw * 118.0 / 84.0 + 0.5);
  _gap = floor(cw * 0.19 + 0.5);
  _x0 = floor((b.size.width - (7 * _cw + 6 * _gap)) / 2);
  _top = floor(cw * 0.22 + 0.5);
  _tabTop = _top + _ch + floor(cw * 0.26 + 0.5);
  _fanUp = floor(_ch * 0.24 + 0.5);
  _fanDown = floor(_ch * 0.08 + 0.5);
  _wasteFan = floor(cw * 0.2 + 0.5);
}

- (CGFloat)columnX:(int)col
{
  return _x0 + col * (_cw + _gap);
}

- (NSRect)slotRect:(int)pile
{
  int col;
  CGFloat y = _top;
  if (pile == SolStock)
    col = 0;
  else if (pile == SolWaste)
    col = 1;
  else if (SolIsFound(pile))
    col = 3 + (pile - SolFound0);
  else
    {
      col = pile - SolTab0;
      y = _tabTop;
    }
  return NSMakeRect([self columnX:col], y, _cw, _ch);
}

/* The squeeze factor for a tableau column that would run off the bottom. */
- (CGFloat)squeezeForColumn:(int)pile extra:(int)extra
{
  SolPile *p = &[_game state]->p[pile];
  CGFloat need = 0;
  for (int i = 0; i + 1 < p->n + extra; i++)
    need += (i < p->n && !SolIsUp(p->c[i])) ? _fanDown : _fanUp;
  CGFloat avail = [self bounds].size.height - _tabTop - _ch - floor(_cw * 0.2);
  if (need <= avail || need <= 0)
    return 1.0;
  return MAX(0.3, avail / need);
}

- (NSRect)rectForPile:(int)pile index:(int)idx
{
  NSRect r = [self slotRect:pile];
  SolPile *p = &[_game state]->p[pile];
  if (pile == SolWaste && [_game drawCount] == 3)
    {
      int k = idx - (p->n - 3);
      if (k > 0)
        r.origin.x += k * _wasteFan;
    }
  else if (SolIsTab(pile))
    {
      CGFloat sq = [self squeezeForColumn:pile extra:0];
      CGFloat y = r.origin.y;
      for (int i = 0; i < idx && i < p->n; i++)
        y += floor((SolIsUp(p->c[i]) ? _fanUp : _fanDown) * sq + 0.5);
      r.origin.y = y;
    }
  return r;
}

/* Where a card dropped on pile would land. */
- (NSRect)dropRectForPile:(int)pile
{
  SolPile *p = &[_game state]->p[pile];
  if (SolIsTab(pile) && p->n > 0)
    {
      NSRect r = [self rectForPile:pile index:p->n - 1];
      r.origin.y += _fanUp;
      return r;
    }
  return [self slotRect:pile];
}

- (void)layoutRects:(NSRect *)out
{
  SolState *s = [_game state];
  for (int pile = 0; pile < SolPileCount; pile++)
    for (int i = 0; i < s->p[pile].n; i++)
      out[SolCardId(s->p[pile].c[i])] = [self rectForPile:pile index:i];
}

- (BOOL)isLifted:(int)pile index:(int)i
{
  return _liftSrc == pile && i >= _liftIdx;
}

- (NSRect)liftedRect:(int)i
{
  return NSMakeRect(_liftOrigin.x, _liftOrigin.y + (i - _liftIdx) * _fanUp, _cw, _ch);
}

static CGFloat SolEase(CGFloat t)
{
  t = 1 - t;
  return 1 - t * t * t;
}

- (void)displayRects:(NSRect *)out
{
  [self layoutRects:out];
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  for (int c = 0; c < 52; c++)
    if (_animOn[c])
      {
        CGFloat t = (now - _animStart[c]) / SolAnimTime;
        if (t >= 1)
          continue;
        CGFloat e = SolEase(t);
        NSRect a = _animFrom[c], b = out[c];
        out[c] = NSMakeRect(a.origin.x + (b.origin.x - a.origin.x) * e,
                            a.origin.y + (b.origin.y - a.origin.y) * e,
                            b.size.width, b.size.height);
      }
  if (_liftSrc >= 0)
    {
      SolPile *p = &[_game state]->p[_liftSrc];
      for (int i = _liftIdx; i < p->n; i++)
        out[SolCardId(p->c[i])] = [self liftedRect:i];
    }
}

#pragma mark Animation

- (void)animateFrom:(NSRect *)before
{
  NSRect after[52];
  [self layoutRects:after];
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  BOOL any = NO;
  for (int c = 0; c < 52; c++)
    if (fabs(before[c].origin.x - after[c].origin.x) > 0.5
        || fabs(before[c].origin.y - after[c].origin.y) > 0.5)
      {
        _animFrom[c] = before[c];
        _animStart[c] = now;
        _animOn[c] = YES;
        any = YES;
      }
  if (any && _animTimer == nil)
    {
      _animTimer = [NSTimer timerWithTimeInterval:1.0 / 60.0 target:self
                                         selector:@selector(animTick:)
                                         userInfo:nil repeats:YES];
      [[NSRunLoop currentRunLoop] addTimer:_animTimer forMode:NSDefaultRunLoopMode];
      [[NSRunLoop currentRunLoop] addTimer:_animTimer forMode:NSEventTrackingRunLoopMode];
      [[NSRunLoop currentRunLoop] addTimer:_animTimer forMode:NSModalPanelRunLoopMode];
    }
  [self setNeedsDisplay:YES];
}

- (void)animTick:(NSTimer *)t
{
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  BOOL any = NO;
  for (int c = 0; c < 52; c++)
    if (_animOn[c])
      {
        if (now - _animStart[c] >= SolAnimTime)
          _animOn[c] = NO;
        else
          any = YES;
      }
  if (!any)
    {
      [_animTimer invalidate];
      _animTimer = nil;
    }
  [self setNeedsDisplay:YES];
}

- (BOOL)isAnimating:(int)card
{
  return _animOn[card]
    && [NSDate timeIntervalSinceReferenceDate] - _animStart[card] < SolAnimTime;
}

#pragma mark Drawing

- (void)drawCard:(int)c inRect:(NSRect)r lifted:(BOOL)lifted
{
  [SolCardArt drawShadowForRect:r lifted:lifted];
  if (SolIsUp(c))
    [SolCardArt drawFaceOfCard:c inRect:r fourColour:_fourColour];
  else
    [SolCardArt drawBackInRect:r style:_backStyle];
}

- (void)drawRect:(NSRect)dirty
{
  [self updateMetrics];
  [SolCardArt drawFeltInRect:[self bounds] dark:_dark];
  if (_game == nil)
    return;

  SolState *s = [_game state];
  NSRect rects[52];
  [self displayRects:rects];

  /* Empty places. */
  [SolCardArt drawSlotInRect:[self slotRect:SolStock] kind:SolSlotStock dark:_dark];
  for (int f = SolFound0; f < SolTab0; f++)
    [SolCardArt drawSlotInRect:[self slotRect:f] kind:SolSlotFoundation dark:_dark];
  for (int t = SolTab0; t < SolPileCount; t++)
    if (s->p[t].n == 0 || [self isLifted:t index:0])
      [SolCardArt drawSlotInRect:[self slotRect:t] kind:SolSlotKing dark:_dark];

  /* Resting cards, then cards in flight, then lifted cards. */
  for (int pass = 0; pass < 3; pass++)
    for (int pile = 0; pile < SolPileCount; pile++)
      {
        SolPile *p = &s->p[pile];
        int from = 0;
        if (pass == 0 && (pile == SolStock || SolIsFound(pile) || pile == SolWaste))
          {
            /* Only the top few of a stacked pile can show. */
            from = p->n - (pile == SolWaste ? 4 : 2);
            if (from < 0)
              from = 0;
          }
        for (int i = from; i < p->n; i++)
          {
            int c = p->c[i], id = SolCardId(c);
            BOOL lifted = [self isLifted:pile index:i];
            BOOL flying = !lifted && [self isAnimating:id];
            int want = lifted ? 2 : (flying ? 1 : 0);
            if (want != pass)
              continue;
            if (pass == 0 && !NSIntersectsRect(NSInsetRect(rects[id], -12, -12), dirty))
              continue;
            [self drawCard:c inRect:rects[id] lifted:(pass == 2)];
          }
        /* Marks that belong under the flying and lifted cards. */
        if (pass == 0 && pile == SolPileCount - 1)
          [self drawMarksWithRects:rects];
      }
}

- (void)drawMarksWithRects:(NSRect *)rects
{
  SolState *s = [_game state];
  if (_dropTarget >= 0)
    {
      SolPile *p = &s->p[_dropTarget];
      NSRect r = p->n > 0 ? [self rectForPile:_dropTarget index:p->n - 1]
                          : [self slotRect:_dropTarget];
      [SolCardArt drawOutline:NSInsetRect(r, -1, -1) colour:SolHex(0x12bfe6, 1)
                        width:2.5 glow:YES];
    }
  if (_hintSrc >= 0)
    {
      SolPile *p = &s->p[_hintSrc];
      NSRect r;
      if (_hintSrc == SolStock || p->n == 0)
        r = [self slotRect:_hintSrc];
      else
        {
          r = rects[SolCardId(p->c[_hintIdx])];
          r = NSUnionRect(r, rects[SolCardId(p->c[p->n - 1])]);
        }
      [SolCardArt drawOutline:r colour:SolHex(0xffcb6b, 1) width:3 glow:NO];
    }
  if (_focusVisible && _focusPile >= 0)
    {
      SolPile *p = &s->p[_focusPile];
      NSRect r;
      if (p->n == 0 || _focusIdx < 0)
        r = [self slotRect:_focusPile];
      else if (_liftSrc >= 0 && _liftSrc != _focusPile)
        r = p->n > 0 ? [self rectForPile:_focusPile index:p->n - 1] : [self slotRect:_focusPile];
      else
        r = [self rectForPile:_focusPile index:_focusIdx];
      [[NSColor colorWithCalibratedWhite:1 alpha:0.9] set];
      NSBezierPath *bp = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, -4, -4)
                                                         xRadius:10 yRadius:10];
      CGFloat dash[2] = { 5, 3 };
      [bp setLineDash:dash count:2 phase:0];
      [bp setLineWidth:2];
      [bp stroke];
    }
}

#pragma mark Hit testing

/* Finds the pile and card index under a point; index -1 means the empty slot. */
- (BOOL)hitTestPoint:(NSPoint)pt pile:(int *)pileOut index:(int *)idxOut
{
  SolState *s = [_game state];
  for (int pile = 0; pile < SolPileCount; pile++)
    {
      SolPile *p = &s->p[pile];
      for (int i = p->n - 1; i >= 0; i--)
        if (NSPointInRect(pt, [self rectForPile:pile index:i]))
          {
            *pileOut = pile;
            *idxOut = i;
            return YES;
          }
      if (NSPointInRect(pt, [self slotRect:pile]))
        {
          *pileOut = pile;
          *idxOut = p->n - 1;
          return YES;
        }
    }
  return NO;
}

- (BOOL)canLiftPile:(int)pile index:(int)idx
{
  SolPile *p = &[_game state]->p[pile];
  if (pile == SolStock || idx < 0 || idx >= p->n || !SolIsUp(p->c[idx]))
    return NO;
  if (!SolIsTab(pile))
    return idx == p->n - 1;
  for (int d = SolFound0; d < SolPileCount; d++)
    if ([_game canMoveFrom:pile index:idx to:d])
      return YES;
  /* A valid run that just has nowhere to go can still be picked up. */
  for (int i = idx + 1; i < p->n; i++)
    if (SolIsRed(p->c[i]) == SolIsRed(p->c[i - 1])
        || SolRank(p->c[i - 1]) != SolRank(p->c[i]) + 1)
      return NO;
  return YES;
}

- (int)bestDropForLift
{
  NSRect moving = [self liftedRect:_liftIdx];
  int best = -1;
  CGFloat bestArea = 0;
  for (int d = SolFound0; d < SolPileCount; d++)
    {
      if (![_game canMoveFrom:_liftSrc index:_liftIdx to:d])
        continue;
      SolPile *p = &[_game state]->p[d];
      NSRect r = p->n > 0 ? [self rectForPile:d index:p->n - 1] : [self slotRect:d];
      if (SolIsTab(d) && p->n > 0)
        r.size.height += _fanUp;
      NSRect x = NSIntersectionRect(r, moving);
      CGFloat area = x.size.width * x.size.height;
      if (area > bestArea)
        {
          bestArea = area;
          best = d;
        }
    }
  return best;
}

#pragma mark Actions

- (void)clearHint
{
  if (_hintSrc >= 0)
    {
      _hintSrc = -1;
      [self setNeedsDisplay:YES];
    }
}

- (BOOL)busy
{
  return _game == nil || _finishing || [_game isWon];
}

- (void)didAct
{
  [_delegate tableDidAct:self];
  [_delegate tableDidChange:self];
  [self clampFocus];
  [self scheduleAuto:0.2];
}

- (void)scheduleAuto:(NSTimeInterval)delay
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoStep) object:nil];
  [self performSelector:@selector(autoStep) withObject:nil afterDelay:delay];
}

- (void)autoStep
{
  if (_game == nil)
    return;
  if (_liftSrc >= 0)
    {
      /* Wait until the player puts the cards down. */
      [self scheduleAuto:0.25];
      return;
    }
  if ([_game isWon])
    {
      _finishing = NO;
      if (!_wonReported)
        {
          _wonReported = YES;
          [_delegate tableDidChange:self];
          [_delegate tableDidWin:self];
        }
      return;
    }
  NSRect before[52];
  [self displayRects:before];
  if (_autoSafe && !_finishing && [_game performSafeMove])
    {
      [self animateFrom:before];
      [_delegate tableDidChange:self];
      [self scheduleAuto:0.14];
      return;
    }
  if (_autoFinish && (_finishing || [_game canAutoFinish]))
    {
      _finishing = YES;
      _focusVisible = NO;
      if ([_game performFinishStep])
        {
          [self animateFrom:before];
          [_delegate tableDidChange:self];
          [self scheduleAuto:0.08];
          return;
        }
      _finishing = NO;
    }
}

- (void)drawFromStock
{
  if ([self busy])
    return;
  [self clearHint];
  NSRect before[52];
  [self displayRects:before];
  if ([_game drawFromStock])
    {
      [self animateFrom:before];
      [self didAct];
    }
}

- (void)sendToFoundation:(int)pile
{
  NSRect before[52];
  [self displayRects:before];
  if ([_game sendToFoundation:pile])
    {
      [self animateFrom:before];
      [self didAct];
    }
}

- (void)undo
{
  if (_game == nil || ![_game canUndo])
    return;
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoStep) object:nil];
  _finishing = NO;
  [self cancelLift];
  [self clearHint];
  NSRect before[52];
  [self displayRects:before];
  [_game undo];
  [self animateFrom:before];
  [self clampFocus];
  [_delegate tableDidChange:self];
}

- (void)redo
{
  if (_game == nil || ![_game canRedo])
    return;
  [self cancelLift];
  [self clearHint];
  NSRect before[52];
  [self displayRects:before];
  [_game redo];
  [self animateFrom:before];
  [self clampFocus];
  [_delegate tableDidChange:self];
  [self scheduleAuto:0.2];
}

- (void)showHint
{
  if ([self busy])
    return;
  int src, idx, dst;
  if ([_game findHintSource:&src index:&idx target:&dst])
    {
      _hintSrc = src;
      _hintIdx = idx;
    }
  else
    _hintSrc = -1;
  [self setNeedsDisplay:YES];
  [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(clearHint) object:nil];
  [self performSelector:@selector(clearHint) withObject:nil afterDelay:3.0];
}

- (void)cancelLift
{
  if (_liftSrc < 0)
    return;
  NSRect before[52];
  [self displayRects:before];
  _liftSrc = -1;
  _dropTarget = -1;
  [self animateFrom:before];
}

/* Drops the lifted cards on dst, or slides them back. */
- (void)dropOn:(int)dst
{
  NSRect before[52];
  [self displayRects:before];
  int src = _liftSrc, idx = _liftIdx;
  _liftSrc = -1;
  _dropTarget = -1;
  BOOL moved = dst >= 0 && [_game moveFrom:src index:idx to:dst];
  [self animateFrom:before];
  if (moved && _focusPile == dst)
    _focusIdx = [_game state]->p[dst].n - 1;
  if (moved)
    [self didAct];
}

#pragma mark Mouse

- (void)mouseDown:(NSEvent *)e
{
  [[self window] makeFirstResponder:self];
  _focusVisible = NO;
  _ignoreUntilUp = NO;
  _dragging = NO;
  _downSrc = -1;
  if ([self busy])
    return;
  if (_liftSrc >= 0)
    [self cancelLift];
  [self clearHint];

  NSPoint pt = [self convertPoint:[e locationInWindow] fromView:nil];
  int pile, idx;
  if (![self hitTestPoint:pt pile:&pile index:&idx])
    return;

  if (pile == SolStock)
    {
      [self drawFromStock];
      _ignoreUntilUp = YES;
      return;
    }
  /* A second click counts only on the same card, near the first one,
     so a quick drag after a click is still a drag. */
  BOOL same = (pile == _lastDownPile && idx == _lastDownIdx
               && fabs(pt.x - _lastDownPoint.x) < 6 && fabs(pt.y - _lastDownPoint.y) < 6);
  _lastDownPile = pile;
  _lastDownIdx = idx;
  _lastDownPoint = pt;
  if ([e clickCount] >= 2 && same)
    {
      SolPile *p = &[_game state]->p[pile];
      if (idx == p->n - 1 && !SolIsFound(pile))
        [self sendToFoundation:pile];
      _ignoreUntilUp = YES;
      return;
    }
  if ([self canLiftPile:pile index:idx])
    {
      NSRect r = [self rectForPile:pile index:idx];
      _downSrc = pile;
      _downIdx = idx;
      _downPoint = pt;
      _downOffset = NSMakePoint(pt.x - r.origin.x, pt.y - r.origin.y);
    }
  [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)e
{
  if (_ignoreUntilUp || _downSrc < 0)
    return;
  NSPoint pt = [self convertPoint:[e locationInWindow] fromView:nil];
  if (!_dragging)
    {
      if (fabs(pt.x - _downPoint.x) < 3 && fabs(pt.y - _downPoint.y) < 3)
        return;
      _dragging = YES;
      _liftSrc = _downSrc;
      _liftIdx = _downIdx;
      _liftByKeyboard = NO;
    }
  _liftOrigin = NSMakePoint(pt.x - _downOffset.x, pt.y - _downOffset.y);
  _dropTarget = [self bestDropForLift];
  [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)e
{
  if (_ignoreUntilUp)
    {
      _ignoreUntilUp = NO;
      return;
    }
  if (_dragging && _liftSrc >= 0)
    [self dropOn:_dropTarget];
  _dragging = NO;
  _downSrc = -1;
}

- (void)rightMouseDown:(NSEvent *)e
{
  if ([self busy])
    return;
  NSPoint pt = [self convertPoint:[e locationInWindow] fromView:nil];
  int pile, idx;
  if ([self hitTestPoint:pt pile:&pile index:&idx] && !SolIsFound(pile)
      && pile != SolStock && idx == [_game state]->p[pile].n - 1)
    [self sendToFoundation:pile];
}

#pragma mark Keyboard

- (int)firstUpInPile:(int)pile
{
  SolPile *p = &[_game state]->p[pile];
  for (int i = 0; i < p->n; i++)
    if (SolIsUp(p->c[i]))
      return i;
  return p->n - 1;
}

- (void)clampFocus
{
  if (_focusPile < 0 || _game == nil)
    return;
  SolPile *p = &[_game state]->p[_focusPile];
  if (_focusIdx >= p->n || _focusIdx < 0 || !SolIsTab(_focusPile))
    _focusIdx = p->n - 1;
  if (SolIsTab(_focusPile) && _focusIdx >= 0 && _focusIdx < [self firstUpInPile:_focusPile])
    _focusIdx = [self firstUpInPile:_focusPile];
}

- (void)setFocusPile:(int)pile
{
  _focusPile = pile;
  _focusIdx = [_game state]->p[pile].n - 1;
  [self clampFocus];
}

/* With cards held, hover them over the focused pile. */
- (void)updateKeyboardLift
{
  if (_liftSrc < 0 || !_liftByKeyboard)
    return;
  NSRect r;
  if (_focusPile == _liftSrc)
    r = [self rectForPile:_liftSrc index:_liftIdx];
  else
    r = [self dropRectForPile:_focusPile];
  _liftOrigin = NSMakePoint(r.origin.x + _cw * 0.08, r.origin.y - _cw * 0.18);
  _dropTarget = (_focusPile != _liftSrc
                 && [_game canMoveFrom:_liftSrc index:_liftIdx to:_focusPile])
    ? _focusPile : -1;
}

- (void)moveFocusBy:(int)dx dy:(int)dy
{
  static const int topRow[6] = { SolStock, SolWaste, SolFound0, SolFound0 + 1,
                                 SolFound0 + 2, SolFound0 + 3 };
  static const int topToCol[6] = { 0, 1, 3, 4, 5, 6 };
  if (_focusPile < 0)
    {
      [self setFocusPile:SolTab0];
      return;
    }
  BOOL top = !SolIsTab(_focusPile);
  if (dx != 0)
    {
      if (top)
        {
          int k = 0;
          for (int i = 0; i < 6; i++)
            if (topRow[i] == _focusPile)
              k = i;
          k = (k + dx + 6) % 6;
          [self setFocusPile:topRow[k]];
        }
      else
        {
          int col = (_focusPile - SolTab0 + dx + 7) % 7;
          [self setFocusPile:SolTab0 + col];
        }
      return;
    }
  if (dy < 0)
    {
      if (top)
        return;
      int first = [self firstUpInPile:_focusPile];
      if (_liftSrc < 0 && _focusIdx > first)
        _focusIdx--;
      else
        {
          int col = _focusPile - SolTab0;
          int pile = SolWaste;
          for (int i = 0; i < 6; i++)
            if (topToCol[i] == col)
              pile = topRow[i];
          if (col == 0)
            pile = SolStock;
          [self setFocusPile:pile];
        }
    }
  else if (dy > 0)
    {
      if (top)
        {
          int col = 0;
          for (int i = 0; i < 6; i++)
            if (topRow[i] == _focusPile)
              col = topToCol[i];
          [self setFocusPile:SolTab0 + col];
        }
      else if (_liftSrc < 0 && _focusIdx < [_game state]->p[_focusPile].n - 1)
        _focusIdx++;
    }
}

- (void)keyDown:(NSEvent *)e
{
  NSString *chars = [e charactersIgnoringModifiers];
  if ([chars length] == 0 || ([e modifierFlags] & (NSCommandKeyMask | NSControlKeyMask)))
    {
      [super keyDown:e];
      return;
    }
  unichar ch = [chars characterAtIndex:0];
  if ([self busy])
    return;
  BOOL arrow = (ch == NSLeftArrowFunctionKey || ch == NSRightArrowFunctionKey
                || ch == NSUpArrowFunctionKey || ch == NSDownArrowFunctionKey);
  if (arrow || ch == ' ' || ch == '\r' || ch == 3)
    {
      [self clearHint];
      BOOL wasVisible = _focusVisible;
      _focusVisible = YES;
      if (_focusPile < 0 || !wasVisible)
        {
          if (_focusPile < 0)
            [self setFocusPile:SolTab0];
          if (arrow)
            {
              [self setNeedsDisplay:YES];
              return;
            }
        }
    }
  switch (ch)
    {
    case NSLeftArrowFunctionKey: [self moveFocusBy:-1 dy:0]; break;
    case NSRightArrowFunctionKey: [self moveFocusBy:1 dy:0]; break;
    case NSUpArrowFunctionKey: [self moveFocusBy:0 dy:-1]; break;
    case NSDownArrowFunctionKey: [self moveFocusBy:0 dy:1]; break;
    case ' ':
      if (_liftSrc >= 0)
        {
          if (_focusPile == _liftSrc || _dropTarget < 0)
            [self cancelLift];
          else
            [self dropOn:_dropTarget];
        }
      else if (_focusPile == SolStock)
        [self drawFromStock];
      else if ([self canLiftPile:_focusPile index:_focusIdx])
        {
          _liftSrc = _focusPile;
          _liftIdx = _focusIdx;
          _liftByKeyboard = YES;
        }
      break;
    case '\r':
    case 3:
      if (_liftSrc < 0 && _focusPile >= 0 && !SolIsFound(_focusPile))
        {
          if (_focusPile == SolStock)
            [self drawFromStock];
          else if (_focusIdx == [_game state]->p[_focusPile].n - 1)
            [self sendToFoundation:_focusPile];
        }
      break;
    case 27:
      [self cancelLift];
      break;
    case 'd': case 'D':
      [self drawFromStock];
      break;
    case 'h': case 'H':
      [self showHint];
      break;
    default:
      [super keyDown:e];
      return;
    }
  [self updateKeyboardLift];
  [self setNeedsDisplay:YES];
}

@end
