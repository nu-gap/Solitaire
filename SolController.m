/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import "SolController.h"
#import "SolGame.h"
#import <stdlib.h>

@interface SolBarView : NSView
@end

@implementation SolBarView
- (void)drawRect:(NSRect)r
{
  [[NSColor colorWithCalibratedWhite:0 alpha:0.3] set];
  NSRectFill(NSMakeRect(0, 0, [self bounds].size.width, 1));
}
@end

@implementation SolController
{
  NSWindow *_window;
  SolTableView *_table;
  NSPopUpButton *_drawPopup;
  NSTextField *_status;
  NSTimer *_clock;
  SolStatsPanel *_statsPanel;
  SolOptionsPanel *_optionsPanel;

  SolGame *_game;
  NSTimeInterval _elapsed;      /* seconds banked before the clock last started */
  NSTimeInterval _clockStart;   /* 0 while stopped */
  BOOL _counted;                /* this deal is already in the statistics */
}

#pragma mark Launch

- (void)applicationWillFinishLaunching:(NSNotification *)n
{
  NSDictionary *defs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSNumber numberWithInt:1], @"SolDrawCount",
    [NSNumber numberWithBool:YES], @"SolScoring",
    [NSNumber numberWithBool:YES], @"SolAutoSafe",
    [NSNumber numberWithBool:YES], @"SolAutoFinish",
    [NSNumber numberWithBool:YES], @"SolShowStatus",
    [NSNumber numberWithBool:NO], @"SolFourColour",
    [NSNumber numberWithInt:0], @"SolBackStyle",
    nil];
  [[NSUserDefaults standardUserDefaults] registerDefaults:defs];
  [self buildMenu];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n
{
  [self buildWindow];
  [self applyOptions];
  [self applyAppearance];
  [[NSDistributedNotificationCenter defaultCenter]
    addObserver:self selector:@selector(desktopSettingsChanged:)
           name:@"org.nextbsd.DesktopSettingsChanged" object:nil];

  NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"SolSavedGame"];
  SolGame *resumed = saved ? [[SolGame alloc] initWithArchive:saved] : nil;
  [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"SolSavedGame"];

  if (resumed != nil && ![resumed isWon])
    {
      [self setGame:resumed elapsed:[[saved objectForKey:@"Elapsed"] doubleValue]
            counted:[[saved objectForKey:@"Counted"] boolValue]];
      [self stopClock];    /* the clock waits for the answer */
      [_window makeKeyAndOrderFront:nil];
      NSAlert *a = [[NSAlert alloc] init];
      [a setMessageText:@"Continue your game?"];
      [a setInformativeText:[NSString stringWithFormat:
        @"Deal #%u, draw %d: %d moves, %@ played.", [resumed deal], [resumed drawCount],
        [resumed state]->moves, SolFormatTime((int)_elapsed)]];
      [a addButtonWithTitle:@"Continue"];
      [a addButtonWithTitle:@"New Game"];
      if ([a runModal] != NSAlertFirstButtonReturn)
        [self newGame:nil];
      else
        _clockStart = [NSDate timeIntervalSinceReferenceDate];
    }
  else
    {
      [self dealNumber:[self randomDeal] draw:[self defaultDraw]];
      [_window makeKeyAndOrderFront:nil];
    }
  [_window makeFirstResponder:_table];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app
{
  return YES;
}

- (void)applicationWillTerminate:(NSNotification *)n
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  if (_game != nil && [_game hasStarted] && ![_game isWon])
    {
      NSMutableDictionary *d = [[_game archive] mutableCopy];
      [d setObject:[NSNumber numberWithDouble:[self elapsed]] forKey:@"Elapsed"];
      [d setObject:[NSNumber numberWithBool:_counted] forKey:@"Counted"];
      [u setObject:d forKey:@"SolSavedGame"];
    }
  else
    [u removeObjectForKey:@"SolSavedGame"];
  [u synchronize];
}

#pragma mark Menus

static NSMenuItem *SolItem(NSMenu *m, NSString *title, SEL action, NSString *key, NSUInteger mods)
{
  NSMenuItem *i = (NSMenuItem *)[m addItemWithTitle:title action:action keyEquivalent:key];
  if ([key length] > 0)
    [i setKeyEquivalentModifierMask:mods];
  return i;
}

- (void)buildMenu
{
  NSUInteger cmd = NSCommandKeyMask;
  NSMenu *main = [[NSMenu alloc] initWithTitle:@"Solitaire"];

  NSMenu *app = [[NSMenu alloc] initWithTitle:@"Solitaire"];
  SolItem(app, @"About Solitaire", @selector(showAbout:), @"", 0);
  [app addItem:[NSMenuItem separatorItem]];
  SolItem(app, @"Options…", @selector(showOptions:), @",", cmd);
  [app addItem:[NSMenuItem separatorItem]];
  SolItem(app, @"Hide Solitaire", @selector(hide:), @"h", cmd);
  SolItem(app, @"Quit Solitaire", @selector(terminate:), @"q", cmd);
  [main setSubmenu:app forItem:SolItem(main, @"Solitaire", NULL, @"", 0)];

  NSMenu *game = [[NSMenu alloc] initWithTitle:@"Game"];
  SolItem(game, @"New Game", @selector(newGame:), @"n", cmd);
  SolItem(game, @"Restart", @selector(restartGame:), @"r", cmd);
  SolItem(game, @"Choose Deal…", @selector(chooseDeal:), @"j", cmd);
  [game addItem:[NSMenuItem separatorItem]];
  SolItem(game, @"Draw One", @selector(drawOne:), @"", 0);
  SolItem(game, @"Draw Three", @selector(drawThree:), @"", 0);
  [game addItem:[NSMenuItem separatorItem]];
  SolItem(game, @"Hint", @selector(hint:), @"", 0);
  SolItem(game, @"Draw from Stock", @selector(drawCard:), @"", 0);
  [game addItem:[NSMenuItem separatorItem]];
  SolItem(game, @"Statistics", @selector(showStatistics:), @"s", cmd | NSAlternateKeyMask);
  [main setSubmenu:game forItem:SolItem(main, @"Game", NULL, @"", 0)];

  NSMenu *edit = [[NSMenu alloc] initWithTitle:@"Edit"];
  SolItem(edit, @"Undo", @selector(undoMove:), @"z", cmd);
  SolItem(edit, @"Redo", @selector(redoMove:), @"z", cmd | NSShiftKeyMask);
  [main setSubmenu:edit forItem:SolItem(main, @"Edit", NULL, @"", 0)];

  NSMenu *win = [[NSMenu alloc] initWithTitle:@"Window"];
  SolItem(win, @"Minimize", @selector(performMiniaturize:), @"m", cmd);
  SolItem(win, @"Close", @selector(performClose:), @"w", cmd);
  [main setSubmenu:win forItem:SolItem(main, @"Window", NULL, @"", 0)];
  [NSApp setWindowsMenu:win];

  [NSApp setMainMenu:main];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
  SEL a = [item action];
  if (a == @selector(undoMove:))
    return [_game canUndo];
  if (a == @selector(redoMove:))
    return [_game canRedo];
  if (a == @selector(drawOne:))
    [item setState:[_game drawCount] == 1 ? NSOnState : NSOffState];
  if (a == @selector(drawThree:))
    [item setState:[_game drawCount] == 3 ? NSOnState : NSOffState];
  if (a == @selector(restartGame:))
    return [_game hasStarted];
  return YES;
}

#pragma mark Window

- (NSButton *)barButton:(NSString *)title action:(SEL)action x:(CGFloat *)x in:(NSView *)bar
{
  NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(*x, 8, 80, 24)];
  [b setBezelStyle:NSRoundedBezelStyle];
  [b setTitle:title];
  [b setTarget:self];
  [b setAction:action];
  NSFont *font = [b font] ? [b font] : [NSFont systemFontOfSize:12];
  NSSize ts = [title sizeWithAttributes:
                       [NSDictionary dictionaryWithObject:font forKey:NSFontAttributeName]];
  NSRect f = NSMakeRect(*x, 8, MAX(ceil(ts.width) + 26, 58), 24);
  [b setFrame:f];
  [bar addSubview:b];
  *x += f.size.width + 6;
  return b;
}

- (void)buildWindow
{
  NSRect frame = NSMakeRect(0, 0, 860, 660);
  _window = [[NSWindow alloc] initWithContentRect:frame
                                        styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                  | NSMiniaturizableWindowMask | NSResizableWindowMask
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
  [_window setMinSize:NSMakeSize(560, 460)];
  [_window setTitle:@"Solitaire"];
  [_window center];
  [_window setFrameAutosaveName:@"SolitaireWindow"];

  NSView *content = [_window contentView];
  NSRect b = [content bounds];
  CGFloat barH = 40;

  SolBarView *bar = [[SolBarView alloc] initWithFrame:NSMakeRect(0, b.size.height - barH, b.size.width, barH)];
  [bar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
  CGFloat x = 10;
  [self barButton:@"New Game" action:@selector(newGame:) x:&x in:bar];
  [self barButton:@"Restart" action:@selector(restartGame:) x:&x in:bar];
  [self barButton:@"Undo" action:@selector(undoMove:) x:&x in:bar];
  [self barButton:@"Hint" action:@selector(hint:) x:&x in:bar];
  x += 6;
  _drawPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x, 7, 92, 26) pullsDown:NO];
  [_drawPopup addItemWithTitle:@"Draw 1"];
  [_drawPopup addItemWithTitle:@"Draw 3"];
  [_drawPopup setTarget:self];
  [_drawPopup setAction:@selector(drawPopupChanged:)];
  [bar addSubview:_drawPopup];

  _status = [[NSTextField alloc] initWithFrame:NSMakeRect(b.size.width - 290, 10, 280, 20)];
  [_status setEditable:NO];
  [_status setSelectable:NO];
  [_status setBezeled:NO];
  [_status setBordered:NO];
  [_status setDrawsBackground:NO];
  [_status setAlignment:NSRightTextAlignment];
  [_status setAutoresizingMask:NSViewMinXMargin];
  [bar addSubview:_status];
  [content addSubview:bar];

  _table = [[SolTableView alloc] initWithFrame:NSMakeRect(0, 0, b.size.width, b.size.height - barH)];
  [_table setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [_table setDelegate:self];
  [content addSubview:_table];

  _clock = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self
                                          selector:@selector(clockTick:)
                                          userInfo:nil repeats:YES];
}

- (void)updateStatus
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  if (_game == nil)
    return;
  [_window setTitle:[NSString stringWithFormat:@"Solitaire — Deal #%u", [_game deal]]];
  [_drawPopup selectItemAtIndex:[_game drawCount] == 3 ? 1 : 0];
  if (![u boolForKey:@"SolShowStatus"])
    {
      [_status setStringValue:@""];
      return;
    }
  NSFont *f = [NSFont systemFontOfSize:12.5];
  NSFont *bf = [NSFont boldSystemFontOfSize:12.5];
  NSColor *dim = [[NSColor controlTextColor] colorWithAlphaComponent:0.62];
  NSColor *ink = [NSColor controlTextColor];
  NSMutableAttributedString *s = [[NSMutableAttributedString alloc] init];
  void (^add)(NSString *, NSString *) = ^(NSString *label, NSString *value) {
    if ([s length] > 0)
      [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"     "
        attributes:[NSDictionary dictionaryWithObject:f forKey:NSFontAttributeName]]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:[label stringByAppendingString:@"  "]
      attributes:[NSDictionary dictionaryWithObjectsAndKeys:f, NSFontAttributeName,
                                dim, NSForegroundColorAttributeName, nil]]];
    [s appendAttributedString:[[NSAttributedString alloc] initWithString:value
      attributes:[NSDictionary dictionaryWithObjectsAndKeys:bf, NSFontAttributeName,
                                ink, NSForegroundColorAttributeName, nil]]];
  };
  SolState *st = [_game state];
  if ([_game scoring])
    add(@"Score", [NSString stringWithFormat:@"%d", st->score]);
  add(@"Moves", [NSString stringWithFormat:@"%d", st->moves]);
  add(@"Time", SolFormatTime((int)[self elapsed]));
  [_status setAttributedStringValue:s];
}

#pragma mark Clock

- (NSTimeInterval)elapsed
{
  NSTimeInterval e = _elapsed;
  if (_clockStart > 0)
    e += [NSDate timeIntervalSinceReferenceDate] - _clockStart;
  return e;
}

- (void)stopClock
{
  _elapsed = [self elapsed];
  _clockStart = 0;
}

- (void)clockTick:(NSTimer *)t
{
  if (_clockStart > 0)
    [self updateStatus];
}

#pragma mark Games

- (int)defaultDraw
{
  return [[NSUserDefaults standardUserDefaults] integerForKey:@"SolDrawCount"] == 3 ? 3 : 1;
}

- (unsigned)randomDeal
{
  return arc4random_uniform(999999) + 1;
}

- (void)setGame:(SolGame *)g elapsed:(NSTimeInterval)elapsed counted:(BOOL)counted
{
  _game = g;
  _elapsed = elapsed;
  _clockStart = ([g hasStarted] && ![g isWon]) ? [NSDate timeIntervalSinceReferenceDate] : 0;
  _counted = counted;
  [_table setGame:g];
  [self updateStatus];
}

- (void)dealNumber:(unsigned)deal draw:(int)draw
{
  BOOL scoring = [[NSUserDefaults standardUserDefaults] boolForKey:@"SolScoring"];
  [self setGame:[[SolGame alloc] initWithDeal:deal drawCount:draw scoring:scoring]
        elapsed:0 counted:NO];
}

/* Leaving a deal that was played but not won ends the winning streak. */
- (void)abandonGame
{
  if (_game != nil && _counted && ![_game isWon])
    [SolStats recordAbandonForDraw:[_game drawCount]];
}

- (void)newGame:(id)sender
{
  [self abandonGame];
  [self dealNumber:[self randomDeal] draw:[self defaultDraw]];
}

- (void)restartGame:(id)sender
{
  [self abandonGame];
  [self dealNumber:[_game deal] draw:[_game drawCount]];
}

- (void)chooseDeal:(id)sender
{
  unsigned deal = SolRunChooseDeal([_game deal]);
  if (deal == 0)
    return;
  [self abandonGame];
  [self dealNumber:deal draw:[self defaultDraw]];
  [_window makeKeyAndOrderFront:nil];
}

- (void)switchDraw:(int)draw
{
  if (draw == [_game drawCount])
    return;
  if ([_game hasStarted] && ![_game isWon])
    {
      NSAlert *a = [[NSAlert alloc] init];
      [a setMessageText:[NSString stringWithFormat:@"Play this deal again with draw %@?",
                                                   draw == 3 ? @"three" : @"one"]];
      [a setInformativeText:@"The game in progress ends and the deal starts over."];
      [a addButtonWithTitle:@"Start Over"];
      [a addButtonWithTitle:@"Cancel"];
      if ([a runModal] != NSAlertFirstButtonReturn)
        {
          [self updateStatus];
          return;
        }
    }
  [[NSUserDefaults standardUserDefaults] setInteger:draw forKey:@"SolDrawCount"];
  [self abandonGame];
  [self dealNumber:[_game deal] draw:draw];
}

- (void)drawPopupChanged:(id)sender
{
  [self switchDraw:[_drawPopup indexOfSelectedItem] == 1 ? 3 : 1];
}

- (void)drawOne:(id)sender { [self switchDraw:1]; }
- (void)drawThree:(id)sender { [self switchDraw:3]; }
- (void)undoMove:(id)sender { [_table undo]; }
- (void)redoMove:(id)sender { [_table redo]; }
- (void)hint:(id)sender { [_table showHint]; }
- (void)drawCard:(id)sender { [_table drawFromStock]; }

- (void)showStatistics:(id)sender
{
  if (_statsPanel == nil)
    _statsPanel = [[SolStatsPanel alloc] init];
  [_statsPanel showForDraw:[_game drawCount]];
}

- (void)showOptions:(id)sender
{
  if (_optionsPanel == nil)
    {
      _optionsPanel = [[SolOptionsPanel alloc] init];
      [_optionsPanel setDelegate:self];
    }
  [_optionsPanel show];
}

- (void)showAbout:(id)sender
{
  NSDictionary *o = [NSDictionary dictionaryWithObjectsAndKeys:
    @"Solitaire", @"ApplicationName",
    @"Klondike solitaire for GNUstep", @"ApplicationDescription",
    @"Copyright © 2026 Joseph Maloney", @"Copyright",
    @"BSD-2-Clause", @"CopyrightDescription",
    @"1.0", @"ApplicationRelease",
    nil];
  [NSApp orderFrontStandardAboutPanelWithOptions:o];
}

#pragma mark Table delegate

- (void)tableDidAct:(SolTableView *)table
{
  if (!_counted)
    {
      _counted = YES;
      [SolStats recordStartForDraw:[_game drawCount]];
    }
  if (_clockStart == 0 && ![_game isWon])
    _clockStart = [NSDate timeIntervalSinceReferenceDate];
}

- (void)tableDidChange:(SolTableView *)table
{
  [self updateStatus];
}

- (void)tableDidWin:(SolTableView *)table
{
  [self stopClock];
  int secs = (int)[self elapsed];
  SolState *s = [_game state];
  [SolStats recordWinForDraw:[_game drawCount] deal:[_game deal] seconds:secs
                       moves:s->moves score:s->score scoring:[_game scoring]];
  [self updateStatus];
  [self performSelector:@selector(announceWin) withObject:nil afterDelay:0.4];
}

- (void)announceWin
{
  SolState *s = [_game state];
  NSAlert *a = [[NSAlert alloc] init];
  [a setMessageText:@"You won!"];
  NSString *info = [NSString stringWithFormat:@"Deal #%u in %@ with %d moves",
                             [_game deal], SolFormatTime((int)[self elapsed]), s->moves];
  if ([_game scoring])
    info = [info stringByAppendingFormat:@", scoring %d", s->score];
  [a setInformativeText:[info stringByAppendingString:@"."]];
  [a addButtonWithTitle:@"New Game"];
  [a addButtonWithTitle:@"Play This Deal Again"];
  [a addButtonWithTitle:@"Close"];
  NSInteger r = [a runModal];
  if (r == NSAlertFirstButtonReturn)
    [self newGame:nil];
  else if (r == NSAlertSecondButtonReturn)
    [self restartGame:nil];
}

#pragma mark Options and appearance

- (void)applyOptions
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  [_table setFourColour:[u boolForKey:@"SolFourColour"]];
  [_table setBackStyle:(int)[u integerForKey:@"SolBackStyle"]];
  [_table setAutoSafe:[u boolForKey:@"SolAutoSafe"]];
  [_table setAutoFinish:[u boolForKey:@"SolAutoFinish"]];
}

- (void)optionsDidChange
{
  [self applyOptions];
  [self updateStatus];
}

- (BOOL)systemIsDark
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  NSString *mode = [[u persistentDomainForName:NSGlobalDomain] objectForKey:@"NBAppearance"];
  if (![mode isKindOfClass:[NSString class]])
    mode = [u stringForKey:@"NBAppearance"];
  if ([mode isKindOfClass:[NSString class]] && [mode length] > 0)
    return [[mode lowercaseString] isEqualToString:@"light"] == NO;
  /* No NextBSD setting: judge by the window background. */
  NSColor *c = [[NSColor windowBackgroundColor]
                 colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
  if (c == nil)
    return YES;
  return (0.3 * [c redComponent] + 0.59 * [c greenComponent] + 0.11 * [c blueComponent]) < 0.5;
}

- (void)applyAppearance
{
  [_table setDark:[self systemIsDark]];
  [self updateStatus];
}

- (void)desktopSettingsChanged:(NSNotification *)n
{
  [[NSUserDefaults standardUserDefaults] synchronize];
  /* Give the theme a moment to switch its colours too. */
  [self performSelector:@selector(applyAppearance) withObject:nil afterDelay:0.2];
}

@end
