/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import "SolCardArt.h"
#import "SolGame.h"

NSColor *SolHex(unsigned rgb, CGFloat alpha)
{
  return [NSColor colorWithCalibratedRed:((rgb >> 16) & 0xff) / 255.0
                                   green:((rgb >> 8) & 0xff) / 255.0
                                    blue:(rgb & 0xff) / 255.0
                                   alpha:alpha];
}

static NSFont *SolBoldFont(CGFloat size)
{
  static NSString *name = nil;
  static BOOL looked = NO;
  if (!looked)
    {
      looked = YES;
      NSArray *names = [NSArray arrayWithObjects:@"Inter-ExtraBold", @"Inter-Bold",
                                @"Inter Bold", @"Inter-SemiBold", nil];
      for (NSString *n in names)
        if ([NSFont fontWithName:n size:12] != nil)
          {
            name = n;
            break;
          }
    }
  NSFont *f = name ? [NSFont fontWithName:name size:size] : nil;
  return f ? f : [NSFont boldSystemFontOfSize:size];
}

static CGFloat SolCapHeight(NSFont *f)
{
  CGFloat c = [f capHeight];
  if (c <= 0 || c > [f pointSize])
    c = [f pointSize] * 0.727;
  return c;
}

/* Draws s centred on cx with its capital letters' top at capTop. */
static NSSize SolDrawText(NSString *s, NSFont *f, NSColor *colour, CGFloat cx, CGFloat capTop)
{
  NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
                                        f, NSFontAttributeName,
                                        colour, NSForegroundColorAttributeName, nil];
  NSSize size = [s sizeWithAttributes:attrs];
  CGFloat y = capTop - ([f ascender] - SolCapHeight(f));
  [s drawAtPoint:NSMakePoint(cx - size.width / 2, y) withAttributes:attrs];
  return size;
}

static NSString *SolRankName(int rank)
{
  static NSString *names[] = { @"", @"A", @"2", @"3", @"4", @"5", @"6", @"7",
                               @"8", @"9", @"10", @"J", @"Q", @"K" };
  return names[rank];
}

static NSBezierPath *SolRoundRect(NSRect r, CGFloat radius)
{
  return [NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius];
}

@implementation SolCardArt

+ (CGFloat)cornerRadiusForWidth:(CGFloat)w
{
  return floor(w * 8.0 / 84.0 + 0.5);
}

+ (void)drawFeltInRect:(NSRect)r dark:(BOOL)dark
{
  NSColor *base = dark ? SolHex(0x16343a, 1) : SolHex(0x3d7f74, 1);
  NSColor *hi = dark ? SolHex(0x1f4a52, 1) : SolHex(0x4f978a, 1);
  [base set];
  NSRectFill(r);

  /* An ellipse 120% wide and 90% tall, centred on the top edge, that
     reaches the base colour at 70%. */
  CGFloat ry = r.size.height * 0.9;
  CGFloat rx = r.size.width * 1.2;
  if (ry < 1)
    return;
  NSGradient *g = [[NSGradient alloc] initWithStartingColor:hi endingColor:base];
  [NSGraphicsContext saveGraphicsState];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:NSMidX(r) yBy:NSMinY(r)];
  [t scaleXBy:rx / ry yBy:1.0];
  [t concat];
  [g drawFromCenter:NSZeroPoint radius:0
           toCenter:NSZeroPoint radius:ry * 0.7
            options:0];
  [NSGraphicsContext restoreGraphicsState];
}

+ (void)drawSlotInRect:(NSRect)r kind:(SolSlotKind)kind dark:(BOOL)dark
{
  CGFloat w = r.size.width;
  CGFloat radius = [self cornerRadiusForWidth:w];
  NSColor *ink = [NSColor colorWithCalibratedWhite:1.0 alpha:dark ? 0.14 : 0.22];
  NSBezierPath *p = SolRoundRect(NSInsetRect(r, 1, 1), radius);
  [p setLineWidth:2];
  [ink set];
  [p stroke];

  NSColor *mark = [NSColor colorWithCalibratedWhite:1.0 alpha:dark ? 0.22 : 0.30];
  if (kind == SolSlotFoundation || kind == SolSlotKing)
    {
      NSFont *f = SolBoldFont(floor(w * 30.0 / 84.0));
      SolDrawText(kind == SolSlotFoundation ? @"A" : @"K", f, mark,
                  NSMidX(r), NSMidY(r) - SolCapHeight(f) / 2);
    }
  else if (kind == SolSlotStock)
    {
      /* A circular arrow: turn the waste over. */
      CGFloat rad = w * 0.18;
      NSPoint c = NSMakePoint(NSMidX(r), NSMidY(r));
      NSBezierPath *a = [NSBezierPath bezierPath];
      [a appendBezierPathWithArcWithCenter:c radius:rad startAngle:-60 endAngle:240];
      [a setLineWidth:MAX(2, w * 0.04)];
      [a setLineCapStyle:NSRoundLineCapStyle];
      [mark set];
      [a stroke];
      CGFloat ang = -60 * M_PI / 180;
      NSPoint tip = NSMakePoint(c.x + rad * cos(ang), c.y + rad * sin(ang));
      CGFloat s = w * 0.07;
      NSBezierPath *h = [NSBezierPath bezierPath];
      [h moveToPoint:NSMakePoint(tip.x + s, tip.y - s * 0.2)];
      [h lineToPoint:NSMakePoint(tip.x - s * 0.9, tip.y - s * 0.6)];
      [h lineToPoint:NSMakePoint(tip.x - s * 0.1, tip.y + s * 1.1)];
      [h closePath];
      [h fill];
    }
}

+ (void)drawShadowForRect:(NSRect)r lifted:(BOOL)lifted
{
  CGFloat radius = [self cornerRadiusForWidth:r.size.width];
  if (lifted)
    {
      for (int i = 5; i >= 1; i--)
        {
          NSRect s = NSOffsetRect(NSInsetRect(r, -i * 1.6, -i * 1.6), 0, 6 + i);
          [[NSColor colorWithCalibratedWhite:0 alpha:0.07] set];
          [SolRoundRect(s, radius + i * 1.6) fill];
        }
    }
  else
    {
      [[NSColor colorWithCalibratedWhite:0 alpha:0.30] set];
      [SolRoundRect(NSOffsetRect(r, 0, 1), radius) fill];
    }
}

+ (void)drawOutline:(NSRect)r colour:(NSColor *)colour width:(CGFloat)lw glow:(BOOL)glow
{
  CGFloat radius = [self cornerRadiusForWidth:r.size.width];
  if (glow)
    {
      NSBezierPath *g = SolRoundRect(NSInsetRect(r, -lw * 1.5, -lw * 1.5), radius + lw * 1.5);
      [g setLineWidth:lw * 2];
      [[colour colorWithAlphaComponent:0.25] set];
      [g stroke];
    }
  NSBezierPath *p = SolRoundRect(NSInsetRect(r, -lw / 2, -lw / 2), radius + lw / 2);
  [p setLineWidth:lw];
  [colour set];
  [p stroke];
}

#pragma mark Suits

/* Suit shapes, designed in a unit square with y pointing down. */
static NSPoint U(NSRect r, CGFloat x, CGFloat y)
{
  return NSMakePoint(r.origin.x + x * r.size.width, r.origin.y + y * r.size.height);
}

static void SolCurve(NSBezierPath *p, NSRect r, CGFloat x1, CGFloat y1,
                     CGFloat x2, CGFloat y2, CGFloat x, CGFloat y)
{
  [p curveToPoint:U(r, x, y) controlPoint1:U(r, x1, y1) controlPoint2:U(r, x2, y2)];
}

static void SolStem(NSRect r)
{
  NSBezierPath *s = [NSBezierPath bezierPath];
  [s moveToPoint:U(r, 0.46, 0.58)];
  SolCurve(s, r, 0.46, 0.80, 0.38, 0.92, 0.25, 0.98);
  [s lineToPoint:U(r, 0.75, 0.98)];
  SolCurve(s, r, 0.62, 0.92, 0.54, 0.80, 0.54, 0.58);
  [s closePath];
  [s fill];
}

+ (void)drawSuit:(int)suit inRect:(NSRect)r colour:(NSColor *)colour
{
  [colour set];
  NSBezierPath *p = [NSBezierPath bezierPath];
  switch (suit)
    {
    case 1: /* hearts */
      [p moveToPoint:U(r, 0.5, 0.96)];
      SolCurve(p, r, 0.36, 0.80, 0.02, 0.60, 0.02, 0.32);
      SolCurve(p, r, 0.02, 0.13, 0.15, 0.04, 0.28, 0.04);
      SolCurve(p, r, 0.40, 0.04, 0.48, 0.12, 0.5, 0.22);
      SolCurve(p, r, 0.52, 0.12, 0.60, 0.04, 0.72, 0.04);
      SolCurve(p, r, 0.85, 0.04, 0.98, 0.13, 0.98, 0.32);
      SolCurve(p, r, 0.98, 0.60, 0.64, 0.80, 0.5, 0.96);
      [p closePath];
      [p fill];
      break;
    case 2: /* diamonds */
      [p moveToPoint:U(r, 0.5, 0.02)];
      SolCurve(p, r, 0.60, 0.18, 0.72, 0.34, 0.88, 0.5);
      SolCurve(p, r, 0.72, 0.66, 0.60, 0.82, 0.5, 0.98);
      SolCurve(p, r, 0.40, 0.82, 0.28, 0.66, 0.12, 0.5);
      SolCurve(p, r, 0.28, 0.34, 0.40, 0.18, 0.5, 0.02);
      [p closePath];
      [p fill];
      break;
    case 3: /* clubs */
      {
        CGFloat d = 0.42;
        [[NSBezierPath bezierPathWithOvalInRect:
          NSMakeRect(U(r, 0.5 - d / 2, 0.03).x, U(r, 0, 0.03).y,
                     d * r.size.width, d * r.size.height)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:
          NSMakeRect(U(r, 0.04, 0).x, U(r, 0, 0.36).y,
                     d * r.size.width, d * r.size.height)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:
          NSMakeRect(U(r, 0.54, 0).x, U(r, 0, 0.36).y,
                     d * r.size.width, d * r.size.height)] fill];
        [[NSBezierPath bezierPathWithOvalInRect:
          NSMakeRect(U(r, 0.36, 0).x, U(r, 0, 0.36).y,
                     0.28 * r.size.width, 0.28 * r.size.height)] fill];
        SolStem(r);
      }
      break;
    default: /* spades */
      [p moveToPoint:U(r, 0.5, 0.02)];
      SolCurve(p, r, 0.62, 0.20, 0.98, 0.36, 0.98, 0.60);
      SolCurve(p, r, 0.98, 0.76, 0.86, 0.84, 0.73, 0.84);
      SolCurve(p, r, 0.63, 0.84, 0.55, 0.79, 0.5, 0.70);
      SolCurve(p, r, 0.45, 0.79, 0.37, 0.84, 0.27, 0.84);
      SolCurve(p, r, 0.14, 0.84, 0.02, 0.76, 0.02, 0.60);
      SolCurve(p, r, 0.02, 0.36, 0.38, 0.20, 0.5, 0.02);
      [p closePath];
      [p fill];
      SolStem(r);
      break;
    }
}

#pragma mark Cards

static NSColor *SolSuitColour(int suit, BOOL four)
{
  switch (suit)
    {
    case 1: return SolHex(0xc8323c, 1);
    case 2: return four ? SolHex(0x2364c4, 1) : SolHex(0xc8323c, 1);
    case 3: return four ? SolHex(0x1c7a3f, 1) : SolHex(0x1d1f24, 1);
    default: return SolHex(0x1d1f24, 1);
    }
}

static void SolDrawIndex(int card, NSRect r, NSColor *colour)
{
  CGFloat w = r.size.width;
  NSFont *f = SolBoldFont(w * (SolRank(card) == 10 ? 17.0 : 19.0) / 84.0);
  NSString *rank = SolRankName(SolRank(card));
  NSSize rs = [rank sizeWithAttributes:
                      [NSDictionary dictionaryWithObject:f forKey:NSFontAttributeName]];
  CGFloat suitW = w * 14.0 / 84.0;
  CGFloat colW = MAX(rs.width, suitW);
  CGFloat cx = r.origin.x + w * 6.0 / 84.0 + colW / 2;
  CGFloat top = r.origin.y + w * 7.0 / 84.0;
  SolDrawText(rank, f, colour, cx, top);
  CGFloat capH = SolCapHeight(SolBoldFont(w * 19.0 / 84.0));
  NSRect sr = NSMakeRect(cx - suitW / 2, top + capH + w * 4.0 / 84.0, suitW, suitW);
  [SolCardArt drawSuit:SolSuit(card) inRect:sr colour:colour];
}

+ (void)drawFaceOfCard:(int)card inRect:(NSRect)r fourColour:(BOOL)four
{
  CGFloat w = r.size.width;
  CGFloat radius = [self cornerRadiusForWidth:w];
  NSBezierPath *body = SolRoundRect(NSInsetRect(r, 0.5, 0.5), radius);
  [SolHex(0xfbfbfa, 1) set];
  [body fill];
  [body setLineWidth:1];
  [SolHex(0xc9cdd4, 1) set];
  [body stroke];

  int suit = SolSuit(card), rank = SolRank(card);
  NSColor *colour = SolSuitColour(suit, four);

  SolDrawIndex(card, r, colour);
  [NSGraphicsContext saveGraphicsState];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:NSMidX(r) yBy:NSMidY(r)];
  [t rotateByDegrees:180];
  [t translateXBy:-NSMidX(r) yBy:-NSMidY(r)];
  [t concat];
  SolDrawIndex(card, r, colour);
  [NSGraphicsContext restoreGraphicsState];

  if (rank >= 11)
    {
      NSRect box = NSMakeRect(0, 0, floor(w * 48.0 / 84.0), floor(w * 66.0 / 84.0));
      box.origin.x = floor(NSMidX(r) - box.size.width / 2) + 0.5;
      box.origin.y = floor(NSMidY(r) - box.size.height / 2) + 0.5;
      NSBezierPath *bp = SolRoundRect(box, w * 5.0 / 84.0);
      [bp setLineWidth:MAX(1, w * 1.5 / 84.0)];
      [[colour colorWithAlphaComponent:0.9] set];
      [bp stroke];
      NSFont *f = SolBoldFont(w * 34.0 / 84.0);
      SolDrawText(SolRankName(rank), f, [colour colorWithAlphaComponent:0.95],
                  NSMidX(box), NSMidY(box) - SolCapHeight(f) / 2);
    }
  else
    {
      CGFloat s = w * (rank == 1 ? 46.0 : 36.0) / 84.0;
      NSRect pip = NSMakeRect(NSMidX(r) - s / 2, NSMidY(r) - s / 2, s, s);
      [self drawSuit:suit inRect:pip colour:colour];
    }
}

+ (void)drawBackInRect:(NSRect)r style:(int)style
{
  unsigned fill[] = { 0x1f4e63, 0x3b2a55, 0x5a2a22 };
  unsigned edge[] = { 0x0d2733, 0x22173a, 0x331611 };
  unsigned ink[] = { 0x12bfe6, 0xc792ea, 0xf78c6c };
  if (style < 0 || style > 2)
    style = 0;
  CGFloat w = r.size.width;
  CGFloat radius = [self cornerRadiusForWidth:w];
  NSBezierPath *body = SolRoundRect(NSInsetRect(r, 0.5, 0.5), radius);
  [SolHex(fill[style], 1) set];
  [body fill];

  /* Fine diagonal stripes. */
  [NSGraphicsContext saveGraphicsState];
  [body addClip];
  CGFloat step = MAX(4, w * 10.0 / 84.0);
  NSBezierPath *stripes = [NSBezierPath bezierPath];
  for (CGFloat x = r.origin.x - r.size.height; x < NSMaxX(r); x += step)
    {
      [stripes moveToPoint:NSMakePoint(x, NSMaxY(r))];
      [stripes lineToPoint:NSMakePoint(x + r.size.height, NSMinY(r))];
    }
  [stripes setLineWidth:step * 0.35];
  [[NSColor colorWithCalibratedWhite:1 alpha:0.06] set];
  [stripes stroke];
  [NSGraphicsContext restoreGraphicsState];

  [body setLineWidth:1];
  [SolHex(edge[style], 1) set];
  [body stroke];

  CGFloat inset = w * 7.0 / 84.0;
  NSBezierPath *frame = SolRoundRect(NSInsetRect(r, inset, inset), w * 5.0 / 84.0);
  [frame setLineWidth:MAX(1, w * 1.5 / 84.0)];
  [SolHex(ink[style], 0.55) set];
  [frame stroke];

  /* The NextBSD cube: M20 2 38 12v20L20 42 2 32V12z, M2 12l18 10 18-10M20 22v20
     in a 40 x 44 box, drawn 34 points wide on an 84 point card. */
  CGFloat k = (w * 34.0 / 84.0) / 40.0;
  CGFloat ox = NSMidX(r) - 20 * k, oy = NSMidY(r) - 22 * k;
#define CP(x, y) NSMakePoint(ox + (x) * k, oy + (y) * k)
  NSBezierPath *hex = [NSBezierPath bezierPath];
  [hex moveToPoint:CP(20, 2)];
  [hex lineToPoint:CP(38, 12)];
  [hex lineToPoint:CP(38, 32)];
  [hex lineToPoint:CP(20, 42)];
  [hex lineToPoint:CP(2, 32)];
  [hex lineToPoint:CP(2, 12)];
  [hex closePath];
  NSBezierPath *inner = [NSBezierPath bezierPath];
  [inner moveToPoint:CP(2, 12)];
  [inner lineToPoint:CP(20, 22)];
  [inner lineToPoint:CP(38, 12)];
  [inner moveToPoint:CP(20, 22)];
  [inner lineToPoint:CP(20, 42)];
#undef CP
  [SolHex(ink[style], 0.18) set];
  [hex fill];
  CGFloat lw = MAX(1, 1.6 * k);
  [hex setLineWidth:lw];
  [hex setLineJoinStyle:NSRoundLineJoinStyle];
  [inner setLineWidth:lw];
  [inner setLineJoinStyle:NSRoundLineJoinStyle];
  [SolHex(ink[style], 1) set];
  [hex stroke];
  [inner stroke];
}

@end
