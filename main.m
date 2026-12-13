/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import <AppKit/AppKit.h>
#import "SolController.h"

int main(int argc, const char *argv[])
{
  @autoreleasepool
    {
      [NSApplication sharedApplication];
      SolController *controller = [[SolController alloc] init];
      [NSApp setDelegate:controller];
      [NSApp run];
    }
  return 0;
}
