# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 Joseph Maloney

include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Solitaire
Solitaire_OBJC_FILES = \
	main.m \
	SolController.m \
	SolGame.m \
	SolTableView.m \
	SolCardArt.m \
	SolPanels.m
Solitaire_RESOURCE_FILES = Resources/Solitaire.png
Solitaire_APPLICATION_ICON = Solitaire.png

ADDITIONAL_OBJCFLAGS += -fobjc-arc -Wall

include $(GNUSTEP_MAKEFILES)/application.make
