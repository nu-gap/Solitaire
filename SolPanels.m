/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import "SolPanels.h"

NSString *SolFormatTime(int secs)
{
  if (secs < 0)
    secs = 0;
  if (secs >= 3600)
    return [NSString stringWithFormat:@"%d:%02d:%02d", secs / 3600, (secs / 60) % 60, secs % 60];
  return [NSString stringWithFormat:@"%d:%02d", secs / 60, secs % 60];
}

static NSString *SolGrouped(int n)
{
  NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
  [f setNumberStyle:NSNumberFormatterDecimalStyle];
  NSString *s = [f stringFromNumber:[NSNumber numberWithInt:n]];
  return s ? s : [NSString stringWithFormat:@"%d", n];
}

#pragma mark Statistics store

@implementation SolStats

+ (NSString *)keyForDraw:(int)draw
{
  return draw == 3 ? @"SolStatsDraw3" : @"SolStatsDraw1";
}

+ (NSDictionary *)statsForDraw:(int)draw
{
  NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:[self keyForDraw:draw]];
  return d ? d : [NSDictionary dictionary];
}

+ (void)update:(int)draw with:(void (^)(NSMutableDictionary *))block
{
  NSMutableDictionary *d = [[self statsForDraw:draw] mutableCopy];
  block(d);
  [[NSUserDefaults standardUserDefaults] setObject:d forKey:[self keyForDraw:draw]];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

static int SolInt(NSDictionary *d, NSString *k)
{
  return [[d objectForKey:k] intValue];
}

static void SolSetInt(NSMutableDictionary *d, NSString *k, int v)
{
  [d setObject:[NSNumber numberWithInt:v] forKey:k];
}

+ (void)recordStartForDraw:(int)draw
{
  [self update:draw with:^(NSMutableDictionary *d) {
    SolSetInt(d, @"Played", SolInt(d, @"Played") + 1);
  }];
}

+ (void)recordAbandonForDraw:(int)draw
{
  [self update:draw with:^(NSMutableDictionary *d) {
    SolSetInt(d, @"Streak", 0);
  }];
}

+ (void)recordWinForDraw:(int)draw deal:(unsigned)deal seconds:(int)secs
                   moves:(int)moves score:(int)score scoring:(BOOL)scoring
{
  [self update:draw with:^(NSMutableDictionary *d) {
    SolSetInt(d, @"Won", SolInt(d, @"Won") + 1);
    int streak = SolInt(d, @"Streak") + 1;
    SolSetInt(d, @"Streak", streak);
    if (streak > SolInt(d, @"BestStreak"))
      SolSetInt(d, @"BestStreak", streak);
    if ([d objectForKey:@"FastestTime"] == nil || secs < SolInt(d, @"FastestTime"))
      {
        SolSetInt(d, @"FastestTime", secs);
        SolSetInt(d, @"FastestDeal", (int)deal);
      }
    if ([d objectForKey:@"FewestMoves"] == nil || moves < SolInt(d, @"FewestMoves"))
      {
        SolSetInt(d, @"FewestMoves", moves);
        SolSetInt(d, @"FewestDeal", (int)deal);
      }
    if (scoring && score > SolInt(d, @"HighScore"))
      SolSetInt(d, @"HighScore", score);
  }];
}

+ (void)resetDraw:(int)draw
{
  [[NSUserDefaults standardUserDefaults] removeObjectForKey:[self keyForDraw:draw]];
  [[NSUserDefaults standardUserDefaults] synchronize];
}

@end

#pragma mark Small view helpers

@interface SolFlippedView : NSView
@end
@implementation SolFlippedView
- (BOOL)isFlipped { return YES; }
@end

static NSTextField *SolLabel(NSString *text, NSRect frame, NSTextAlignment align)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame:frame];
  [t setStringValue:text];
  [t setEditable:NO];
  [t setSelectable:NO];
  [t setBezeled:NO];
  [t setBordered:NO];
  [t setDrawsBackground:NO];
  [t setAlignment:align];
  return t;
}

static NSButton *SolButton(NSString *title, NSRect frame, NSButtonType type, id target, SEL action)
{
  NSButton *b = [[NSButton alloc] initWithFrame:frame];
  [b setButtonType:type];
  if (type == NSMomentaryPushInButton)
    [b setBezelStyle:NSRoundedBezelStyle];
  [b setTitle:title];
  [b setTarget:target];
  [b setAction:action];
  return b;
}

static NSPanel *SolMakePanel(NSString *title, NSSize size)
{
  NSPanel *p = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                          styleMask:NSTitledWindowMask | NSClosableWindowMask
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
  [p setTitle:title];
  [p setReleasedWhenClosed:NO];
  [p setFloatingPanel:NO];
  [p setHidesOnDeactivate:NO];
  SolFlippedView *v = [[SolFlippedView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
  [p setContentView:v];
  [p center];
  return p;
}

#pragma mark Statistics panel

/* Mixes two system colours into an opaque one; translucent fills are not
   composited the same way by every backend. */
static NSColor *SolMix(NSColor *a, NSColor *b, CGFloat t)
{
  NSColor *x = [a colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  NSColor *y = [b colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (x == nil || y == nil)
    return a;
  return [NSColor colorWithCalibratedRed:[x redComponent] * (1 - t) + [y redComponent] * t
                                   green:[x greenComponent] * (1 - t) + [y greenComponent] * t
                                    blue:[x blueComponent] * (1 - t) + [y blueComponent] * t
                                   alpha:1];
}

@interface SolStatsView : SolFlippedView
@property (nonatomic) int draw;
@end

@implementation SolStatsView

- (void)drawRect:(NSRect)r
{
  NSDictionary *d = [SolStats statsForDraw:_draw];
  NSColor *ink = [NSColor controlTextColor];
  NSColor *bg = [NSColor windowBackgroundColor];
  NSColor *dim = SolMix(bg, ink, 0.62);
  NSColor *line = SolMix(bg, ink, 0.16);
  NSColor *fill = SolMix(bg, ink, 0.05);
  NSFont *big = [NSFont boldSystemFontOfSize:20];
  NSFont *small = [NSFont systemFontOfSize:11];
  NSFont *body = [NSFont systemFontOfSize:12.5];

  int played = SolInt(d, @"Played"), won = SolInt(d, @"Won");
  NSString *pct = played > 0 ? [NSString stringWithFormat:@"%d%%", (int)((won * 100.0) / played + 0.5)] : @"—";
  NSString *bigs[3] = { SolGrouped(played), pct, SolGrouped(SolInt(d, @"BestStreak")) };
  NSString *names[3] = { @"Played", @"Won", @"Best streak" };

  CGFloat W = [self bounds].size.width, pad = 20, gap = 8;
  CGFloat bw = floor((W - 2 * pad - 2 * gap) / 3);
  for (int i = 0; i < 3; i++)
    {
      NSRect box = NSMakeRect(pad + i * (bw + gap) + 0.5, 50.5, bw, 54);
      NSBezierPath *bp = [NSBezierPath bezierPathWithRoundedRect:box xRadius:6 yRadius:6];
      [fill set];
      [bp fill];
      [line set];
      [bp stroke];
      [bigs[i] drawAtPoint:NSMakePoint(box.origin.x + 10, box.origin.y + 6)
            withAttributes:[NSDictionary dictionaryWithObjectsAndKeys:big, NSFontAttributeName,
                                         ink, NSForegroundColorAttributeName, nil]];
      [names[i] drawAtPoint:NSMakePoint(box.origin.x + 10, box.origin.y + 33)
             withAttributes:[NSDictionary dictionaryWithObjectsAndKeys:small, NSFontAttributeName,
                                          dim, NSForegroundColorAttributeName, nil]];
    }

  NSString *fast = [d objectForKey:@"FastestTime"]
    ? [NSString stringWithFormat:@"%@ · Deal #%d", SolFormatTime(SolInt(d, @"FastestTime")),
                SolInt(d, @"FastestDeal")] : @"—";
  NSString *fewest = [d objectForKey:@"FewestMoves"]
    ? [NSString stringWithFormat:@"%d · Deal #%d", SolInt(d, @"FewestMoves"),
                SolInt(d, @"FewestDeal")] : @"—";
  int streak = SolInt(d, @"Streak");
  NSString *rows[4][2] = {
    { @"Fastest win", fast },
    { @"Fewest moves", fewest },
    { @"High score", [d objectForKey:@"HighScore"] ? SolGrouped(SolInt(d, @"HighScore")) : @"—" },
    { @"Current streak", [NSString stringWithFormat:@"%d %@", streak, streak == 1 ? @"win" : @"wins"] }
  };
  NSDictionary *la = [NSDictionary dictionaryWithObjectsAndKeys:body, NSFontAttributeName,
                                   ink, NSForegroundColorAttributeName, nil];
  CGFloat y = 120;
  for (int i = 0; i < 4; i++)
    {
      [rows[i][0] drawAtPoint:NSMakePoint(pad, y) withAttributes:la];
      NSSize s = [rows[i][1] sizeWithAttributes:la];
      [rows[i][1] drawAtPoint:NSMakePoint(W - pad - s.width, y) withAttributes:la];
      [line set];
      NSRectFill(NSMakeRect(pad, y + 23, W - 2 * pad, 1));
      y += 28;
    }
}

@end

@implementation SolStatsPanel
{
  NSPanel *_panel;
  SolStatsView *_view;
  NSPopUpButton *_mode;
}

- (void)build
{
  _panel = SolMakePanel(@"Statistics", NSMakeSize(380, 290));
  NSView *c = [_panel contentView];
  _view = [[SolStatsView alloc] initWithFrame:[c bounds]];
  [c addSubview:_view];
  _mode = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(130, 12, 120, 26) pullsDown:NO];
  [_mode addItemWithTitle:@"Draw 1"];
  [_mode addItemWithTitle:@"Draw 3"];
  [_mode setTarget:self];
  [_mode setAction:@selector(modeChanged:)];
  [_view addSubview:_mode];
  [_view addSubview:SolButton(@"Reset…", NSMakeRect(20, 246, 90, 28),
                              NSMomentaryPushInButton, self, @selector(reset:))];
  NSButton *done = SolButton(@"Done", NSMakeRect(270, 246, 90, 28),
                             NSMomentaryPushInButton, self, @selector(done:));
  [done setKeyEquivalent:@"\r"];
  [_view addSubview:done];
}

- (void)refresh
{
  [_panel setTitle:[NSString stringWithFormat:@"Statistics — Klondike, Draw %d", _view.draw]];
  [_mode selectItemAtIndex:_view.draw == 3 ? 1 : 0];
  [_view setNeedsDisplay:YES];
}

- (void)showForDraw:(int)draw
{
  if (_panel == nil)
    [self build];
  _view.draw = draw == 3 ? 3 : 1;
  [self refresh];
  [_panel makeKeyAndOrderFront:nil];
}

- (void)modeChanged:(id)sender
{
  _view.draw = [_mode indexOfSelectedItem] == 1 ? 3 : 1;
  [self refresh];
}

- (void)reset:(id)sender
{
  NSAlert *a = [[NSAlert alloc] init];
  [a setMessageText:[NSString stringWithFormat:@"Reset the statistics for Draw %d?", _view.draw]];
  [a setInformativeText:@"Games played, wins, streaks and best times are cleared. This cannot be undone."];
  [a addButtonWithTitle:@"Reset"];
  [a addButtonWithTitle:@"Cancel"];
  if ([a runModal] == NSAlertFirstButtonReturn)
    {
      [SolStats resetDraw:_view.draw];
      [self refresh];
    }
}

- (void)done:(id)sender
{
  [_panel orderOut:nil];
}

@end

#pragma mark Options panel

@implementation SolOptionsPanel
{
  NSPanel *_panel;
  NSButton *_drawOne, *_drawThree, *_scoreStd, *_scoreNone;
  NSButton *_safe, *_finish, *_status, *_four;
  NSPopUpButton *_back;
}

- (void)build
{
  _panel = SolMakePanel(@"Options", NSMakeSize(420, 330));
  NSView *v = [_panel contentView];
  CGFloat lx = 20, lw = 150, cx = 180;

  [v addSubview:SolLabel(@"Draw:", NSMakeRect(lx, 20, lw, 20), NSRightTextAlignment)];
  _drawOne = SolButton(@"One", NSMakeRect(cx, 18, 70, 22), NSRadioButton, self, @selector(radio:));
  _drawThree = SolButton(@"Three", NSMakeRect(cx + 80, 18, 80, 22), NSRadioButton, self, @selector(radio:));
  [v addSubview:_drawOne];
  [v addSubview:_drawThree];

  [v addSubview:SolLabel(@"Scoring:", NSMakeRect(lx, 48, lw, 20), NSRightTextAlignment)];
  _scoreStd = SolButton(@"Standard", NSMakeRect(cx, 46, 90, 22), NSRadioButton, self, @selector(radio:));
  _scoreNone = SolButton(@"None", NSMakeRect(cx + 100, 46, 70, 22), NSRadioButton, self, @selector(radio:));
  [v addSubview:_scoreStd];
  [v addSubview:_scoreNone];

  [v addSubview:SolLabel(@"Passes through stock:", NSMakeRect(lx - 10, 76, lw + 10, 20), NSRightTextAlignment)];
  [v addSubview:SolLabel(@"Unlimited", NSMakeRect(cx, 76, 200, 20), NSLeftTextAlignment)];

  _safe = SolButton(@"Move cards to foundations when safe", NSMakeRect(cx - 60, 108, 280, 22),
                    NSSwitchButton, self, @selector(changed:));
  _finish = SolButton(@"Finish the game for me when it's won", NSMakeRect(cx - 60, 134, 280, 22),
                      NSSwitchButton, self, @selector(changed:));
  _status = SolButton(@"Show score, moves and time", NSMakeRect(cx - 60, 160, 280, 22),
                      NSSwitchButton, self, @selector(changed:));
  _four = SolButton(@"Four-colour deck", NSMakeRect(cx - 60, 186, 280, 22),
                    NSSwitchButton, self, @selector(changed:));
  [v addSubview:_safe];
  [v addSubview:_finish];
  [v addSubview:_status];
  [v addSubview:_four];

  [v addSubview:SolLabel(@"Card back:", NSMakeRect(lx, 222, lw, 20), NSRightTextAlignment)];
  _back = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(cx, 218, 120, 26) pullsDown:NO];
  [_back addItemWithTitle:@"Teal"];
  [_back addItemWithTitle:@"Violet"];
  [_back addItemWithTitle:@"Ember"];
  [_back setTarget:self];
  [_back setAction:@selector(changed:)];
  [v addSubview:_back];

  NSTextField *note = SolLabel(@"Draw and scoring apply from the next deal.",
                               NSMakeRect(20, 256, 380, 18), NSCenterTextAlignment);
  [note setFont:[NSFont systemFontOfSize:11]];
  [v addSubview:note];

  NSButton *done = SolButton(@"Done", NSMakeRect(310, 286, 90, 28),
                             NSMomentaryPushInButton, self, @selector(done:));
  [done setKeyEquivalent:@"\r"];
  [v addSubview:done];
}

- (void)load
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  BOOL three = [u integerForKey:@"SolDrawCount"] == 3;
  [_drawOne setState:three ? NSOffState : NSOnState];
  [_drawThree setState:three ? NSOnState : NSOffState];
  BOOL scoring = [u boolForKey:@"SolScoring"];
  [_scoreStd setState:scoring ? NSOnState : NSOffState];
  [_scoreNone setState:scoring ? NSOffState : NSOnState];
  [_safe setState:[u boolForKey:@"SolAutoSafe"] ? NSOnState : NSOffState];
  [_finish setState:[u boolForKey:@"SolAutoFinish"] ? NSOnState : NSOffState];
  [_status setState:[u boolForKey:@"SolShowStatus"] ? NSOnState : NSOffState];
  [_four setState:[u boolForKey:@"SolFourColour"] ? NSOnState : NSOffState];
  NSInteger back = [u integerForKey:@"SolBackStyle"];
  [_back selectItemAtIndex:(back >= 0 && back <= 2) ? back : 0];
}

- (void)show
{
  if (_panel == nil)
    [self build];
  [self load];
  [_panel makeKeyAndOrderFront:nil];
}

- (void)radio:(id)sender
{
  if (sender == _drawOne || sender == _drawThree)
    {
      [_drawOne setState:sender == _drawOne ? NSOnState : NSOffState];
      [_drawThree setState:sender == _drawThree ? NSOnState : NSOffState];
    }
  else
    {
      [_scoreStd setState:sender == _scoreStd ? NSOnState : NSOffState];
      [_scoreNone setState:sender == _scoreNone ? NSOnState : NSOffState];
    }
  [self changed:sender];
}

- (void)changed:(id)sender
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  [u setInteger:[_drawThree state] == NSOnState ? 3 : 1 forKey:@"SolDrawCount"];
  [u setBool:[_scoreStd state] == NSOnState forKey:@"SolScoring"];
  [u setBool:[_safe state] == NSOnState forKey:@"SolAutoSafe"];
  [u setBool:[_finish state] == NSOnState forKey:@"SolAutoFinish"];
  [u setBool:[_status state] == NSOnState forKey:@"SolShowStatus"];
  [u setBool:[_four state] == NSOnState forKey:@"SolFourColour"];
  [u setInteger:[_back indexOfSelectedItem] forKey:@"SolBackStyle"];
  [u synchronize];
  [_delegate optionsDidChange];
}

- (void)done:(id)sender
{
  [_panel orderOut:nil];
}

@end

#pragma mark Choose Deal

@interface SolDealSheet : NSObject
@end
@implementation SolDealSheet
- (void)ok:(id)sender { [NSApp stopModalWithCode:NSOKButton]; }
- (void)cancel:(id)sender { [NSApp stopModalWithCode:NSCancelButton]; }
@end

unsigned SolRunChooseDeal(unsigned current)
{
  SolDealSheet *s = [[SolDealSheet alloc] init];
  NSPanel *p = SolMakePanel(@"Choose Deal", NSMakeSize(320, 130));
  NSView *v = [p contentView];
  [v addSubview:SolLabel(@"Play deal number (1 to 999999):", NSMakeRect(20, 18, 280, 20),
                         NSLeftTextAlignment)];
  NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 44, 280, 24)];
  [field setStringValue:[NSString stringWithFormat:@"%u", current]];
  [v addSubview:field];
  NSButton *cancel = SolButton(@"Cancel", NSMakeRect(110, 86, 90, 28),
                               NSMomentaryPushInButton, s, @selector(cancel:));
  [cancel setKeyEquivalent:@"\e"];
  [v addSubview:cancel];
  NSButton *ok = SolButton(@"Play", NSMakeRect(210, 86, 90, 28),
                           NSMomentaryPushInButton, s, @selector(ok:));
  [ok setKeyEquivalent:@"\r"];
  [v addSubview:ok];
  [p makeKeyAndOrderFront:nil];
  [p makeFirstResponder:field];
  [field selectText:nil];
  NSInteger r = [NSApp runModalForWindow:p];
  unsigned deal = 0;
  if (r == NSOKButton)
    {
      long long n = [[field stringValue] longLongValue];
      if (n >= 1 && n <= 999999)
        deal = (unsigned)n;
    }
  [p orderOut:nil];
  return deal;
}
