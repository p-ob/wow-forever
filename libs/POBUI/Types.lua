---@meta
-- LuaLS type definitions for the shared POBUI library (not loaded by WoW at runtime).

---@alias POBUIRGB number[]
---@alias POBUIRGBA number[]

---@class POBUISoundDef
---@field soundKitKey string
---@field fallbackId integer

---@class POBUITheme
---@field PANEL_BG POBUIRGBA
---@field PANEL_VEIL POBUIRGBA
---@field HEADER_BG POBUIRGBA
---@field HEADER_MARBLE POBUIRGBA
---@field CONTROL_BG POBUIRGBA
---@field CONTROL_HOVER POBUIRGBA
---@field DROPDOWN_BG POBUIRGBA
---@field TAB_IDLE POBUIRGBA
---@field TAB_HOVER POBUIRGBA
---@field TAB_ACTIVE POBUIRGBA
---@field BORDER POBUIRGBA
---@field BORDER_SUBTLE POBUIRGBA
---@field BORDER_GOLD POBUIRGBA
---@field DROPDOWN_BORDER POBUIRGBA
---@field ACCENT POBUIRGBA
---@field SCROLL_TRACK POBUIRGBA
---@field SCROLL_THUMB POBUIRGBA
---@field SCROLL_THUMB_HOVER POBUIRGBA
---@field ROW_BG POBUIRGBA
---@field ROW_HOVER POBUIRGBA
---@field ROW_ACTIVE POBUIRGBA
---@field ROW_SIDEBAR_HOVER POBUIRGBA
---@field ROW_MATCH POBUIRGBA
---@field DANGER POBUIRGBA
---@field SUCCESS POBUIRGBA
---@field WARNING POBUIRGBA
---@field GOLD_HIGHLIGHT POBUIRGBA
---@field DIVIDER POBUIRGBA
---@field CLOSE_HOVER POBUIRGBA
---@field TEXT_GOLD POBUIRGB
---@field TEXT_PARCHMENT POBUIRGB
---@field TEXT_MUTED POBUIRGB
---@field STATUSBAR_TEXTURE string
---@field PANEL_BG_TEXTURE string
---@field PANEL_EDGE_TEXTURE string
---@field HEADER_BG_TEXTURE string
---@field SEARCH_ICON_TEXTURE string
---@field CHEVRON_TEXTURE string
---@field CLEAR_ICON_TEXTURE string
---@field UI_SOUNDS table<string, POBUISoundDef>

---@class POBUIStyledFrame: Frame
---@field _bg Texture
---@field _borders? Texture[]

---@class POBUIStyledButton: Button
---@field _bg Texture
---@field _label? FontString
---@field _icon? Texture
---@field _accent? Texture
---@field _chevron? Texture
---@field _isActive? boolean
---@field _isHovered? boolean

---@class POBUITabButton: Button
---@field _bg Texture
---@field _accent Texture
---@field _label FontString
---@field _isActive? boolean
---@field _isHovered? boolean

---@class POBUITextInput: Frame
---@field _bg Texture
---@field editBox EditBox
---@field placeholder FontString
---@field GetText fun(self: POBUITextInput): string
---@field SetText fun(self: POBUITextInput, text: string)
---@field SetFocus fun(self: POBUITextInput)
---@field ClearFocus fun(self: POBUITextInput)
---@field HasFocus fun(self: POBUITextInput): boolean
---@field SetEnabled fun(self: POBUITextInput, enabled: boolean)
---@field HighlightText fun(self: POBUITextInput)

---@class POBUISearchBox: Frame
---@field _bg Texture
---@field editBox EditBox
---@field placeholder FontString
---@field clearBtn Button
---@field _alwaysShowClear? boolean
---@field SetPlaceholder fun(self: POBUISearchBox, text: string)
---@field Clear fun(self: POBUISearchBox)
---@field GetText fun(self: POBUISearchBox): string

---@class POBUIScrollbarTrack: Frame
---@field _thumb Texture
---@field _onScroll? fun(ratio: number)
---@field _dragging? boolean
---@field _dragOffset? number
---@field _lastRatio? number

---@class POBUIScrollPaneOpts
---@field left? number
---@field top? number
---@field right? number
---@field bottom? number
---@field trackWidth? number
---@field trackRight? number
---@field trackTop? number
---@field trackBottom? number
---@field childWidth? number
---@field wheelStep? number
---@field onScroll? fun(cur: number, maxScroll: number)
---@field onWheel? fun()
---@field onBeforeScroll? fun()

---@class POBUIContextMenuItem
---@field label? string
---@field color? POBUIRGBA
---@field disabled? boolean
---@field isDivider? boolean
---@field onClick? fun()

---@class POBUIContextMenuAnchor
---@field anchor? Frame
---@field upward? boolean
---@field alignRight? boolean

---@class POBUIContextMenuController
---@field Show fun(title?: string, items: POBUIContextMenuItem[], anchorOpts?: POBUIContextMenuAnchor)
---@field ShowSelect fun(title: string, options: { value?: any, label?: string, color?: POBUIRGBA, isDivider?: boolean }[], currentValue: any, onSelect: fun(value: any, option: { value?: any, label?: string, color?: POBUIRGBA, isDivider?: boolean }), anchorOpts?: POBUIContextMenuAnchor)
---@field Hide fun()
---@field IsShown fun(expectedTitle?: string): boolean

---@class POBUIWindowHeaderOpts
---@field height? number
---@field title? string
---@field icon? string
---@field iconSize? number
---@field summary? boolean
---@field movableTarget? Frame
---@field onDragStart? fun()
---@field onDragStop? fun()
---@field onClose? fun()
---@field closeSound? string|false
---@field playSound? fun(key: string)

---@class POBUIWindowHeader: Frame
---@field _icon? Texture
---@field _title FontString
---@field _summary? FontString
---@field _closeBtn? POBUIStyledButton

---@class POBUIModalDialogOpts
---@field name string
---@field width number
---@field height number
---@field title? string
---@field yOffset? number
---@field onClose fun()
---@field playSound? fun(key: string)

---@class POBUICopyDialog
---@field Show fun(text: string, heading?: string)
---@field Hide fun()

---@class POBUIPromptDialog
---@field Show fun(title: string, initialText: string?, okLabel: string?, onSubmit: fun(text: string))
---@field Hide fun()

---@class POBUIMultilinePromptDialog
---@field Show fun(title: string, initialText: string?, okLabel: string?, onSubmit: fun(text: string), maxLetters?: integer)
---@field Hide fun()

---@class POBUIGroupHeaderFrame: Frame
---@field _label FontString

---@class POBUIWidgets
---@field PlaySound fun(soundKey?: string, shouldPlayFn?: fun(): boolean)
---@field SetColor fun(texture: Texture, rgba: POBUIRGBA)
---@field GetMeasuredWidth fun(frame: Region?, fallback: number): number
---@field GetMeasuredHeight fun(frame: Region?, fallback: number): number
---@field SetFontSize fun(obj: (FontString|EditBox)?, size: number)
---@field SetChevronDirection fun(texture: Texture, direction: "right"|"down"|"left"|"up")
---@field CreateChevronTexture fun(parent: Frame, size?: number, direction?: "right"|"down"|"left"|"up"): Texture
---@field CreateClearIconTexture fun(parent: Frame, size?: number): Texture
---@field AttachDropdownChevron fun(btn: POBUIStyledButton): Texture
---@field RegisterEscClosable fun(frameName: string)
---@field AnchorToTopLeft fun(frame?: Frame, savePosition?: fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number))
---@field AnchorToBottomLeft fun(frame?: Frame, savePosition?: fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number))
---@field AttachTooltip fun(frame: Frame, title: string|(fun(): string), description: string|(fun(): string), anchor?: TooltipAnchor)
---@field AddBorder fun(frame: Frame, color?: POBUIRGBA): Texture[]
---@field StylePanel fun(frame: Frame, bgColor?: POBUIRGBA, borderColor?: POBUIRGBA): Texture
---@field SetBorderColor fun(frame: Frame, color: POBUIRGBA)
---@field CreateWowFrame fun(name: string?, parent: Frame, borderColor?: POBUIRGBA): Frame
---@field CreateHeaderBar fun(parent: Frame, height: number): Frame
---@field CreateWindowHeader fun(parent: Frame, opts?: POBUIWindowHeaderOpts): POBUIWindowHeader
---@field CreateStyledButton fun(parent: Frame, label: string, width: number, height?: number, onClick?: fun(self: POBUIStyledButton, button?: string), opts?: { sound?: string|false, playSound?: fun(key: string), bgColor?: POBUIRGBA, hoverColor?: POBUIRGBA, borderColor?: POBUIRGBA }): POBUIStyledButton
---@field CreateDropdownButton fun(parent: Frame, width: number, onClick?: fun(self: POBUIStyledButton, button?: string), opts?: { height?: number, label?: string, sound?: string|false, playSound?: fun(key: string) }): POBUIStyledButton
---@field CreateTitleButton fun(parent: Frame, symbol: string, hoverColor?: POBUIRGBA, onClick?: fun(self: POBUIStyledButton, button?: string), soundKey?: string|false, playSoundFn?: fun(key: string)): POBUIStyledButton
---@field CreateCloseButton fun(parent: Frame, onClick: fun(), soundKey?: string|false, playSoundFn?: fun(key: string)): POBUIStyledButton
---@field CreateTitleIconButton fun(parent: Frame, texturePath: string, hoverColor?: POBUIRGBA, onClick?: fun(self: POBUIStyledButton, button?: string), soundKey?: string|false, playSoundFn?: fun(key: string)): POBUIStyledButton
---@field CreateActionButton fun(parent: Frame, text: string, onClick?: fun(self: POBUIStyledButton, button?: string), soundKey?: string|false, playSoundFn?: fun(key: string)): POBUIStyledButton
---@field SetActionButtonEnabled fun(btn: POBUIStyledButton?, enabled: boolean)
---@field SetTabActive fun(btn: (POBUITabButton|POBUIStyledButton)?, active: boolean, labelText?: string)
---@field CreateTabButton fun(parent: Frame, labelText: string, onClick: fun(self: POBUITabButton), opts?: { width?: number, height?: number, fontObject?: string, sound?: string|false, playSound?: fun(key: string) }): POBUITabButton
---@field CreateTextInput fun(parent: Frame, opts?: { placeholder?: string, maxLetters?: integer, onEnter?: fun(text: string, editBox: EditBox), onEscape?: fun(editBox: EditBox), onChanged?: fun(text: string, userInput?: boolean), onBlur?: fun(text: string, editBox: EditBox), registerFocusGuard?: fun(editBox: EditBox) }): POBUITextInput
---@field CreateSearchBox fun(parent: Frame, placeholder: string, onChanged: fun(text: string), debounceSeconds?: number, opts?: { registerFocusGuard?: fun(editBox: EditBox) }): POBUISearchBox
---@field CreateResizeHandle fun(targetFrame: Frame, onResizeStart?: fun(), onResizeStop?: fun(), tooltipBody?: string): Button
---@field CreateResizeEdges fun(targetFrame: Frame, onResizeStart?: fun(), onResizeStop?: fun()): { handles: table<string, Button>, SetShown: fun(self: table, shown: boolean), Hide: fun(self: table), Show: fun(self: table) }
---@field CreateScrollbar fun(parent: Frame, width?: number, onScroll?: fun(ratio: number)): POBUIScrollbarTrack
---@field UpdateScrollbar fun(track: POBUIScrollbarTrack?, visibleSpan: number, totalSpan: number, currentOffset: number)
---@field CreateScrollPane fun(parent: Frame, opts?: POBUIScrollPaneOpts): ScrollFrame, Frame, POBUIScrollbarTrack, fun(contentHeight: number): number
---@field ApplyScrollHeight fun(scroll: ScrollFrame, child: Frame, updateFn: (fun(contentHeight: number): number), contentHeight: number): number
---@field CreateSectionHeader fun(parent: Frame, yOffset: number, title: string, insetX?: number, lineColor?: number[]): number
---@field GetOrCreateGroupHeader fun(pool: POBUIGroupHeaderFrame[], parent: Frame, idx: integer, height?: number): POBUIGroupHeaderFrame
---@field CreateDialogButton fun(parent: Frame, label: string, isPrimary: boolean, onClick: fun(), playSoundFn?: fun(key: string)): POBUIStyledButton
---@field CreateModalDialog fun(opts: POBUIModalDialogOpts): Frame, Frame, FontString
---@field CreateContextMenuController fun(opts?: { namePrefix?: string, playSound?: fun(key: string) }): POBUIContextMenuController
---@field ShowContextMenu fun(title: string?, items: POBUIContextMenuItem[], anchorOpts?: POBUIContextMenuAnchor)
---@field ShowSelectMenu fun(title: string, options: { value?: any, label?: string, color?: POBUIRGBA, isDivider?: boolean }[], currentValue: any, onSelect: fun(value: any, option: { value?: any, label?: string, color?: POBUIRGBA, isDivider?: boolean }), anchorOpts?: POBUIContextMenuAnchor)
---@field HideContextMenu fun()
---@field IsContextMenuShown fun(expectedTitle?: string): boolean
---@field CreateCopyDialog fun(opts?: { name?: string, defaultTitle?: string, hintText?: string, playSound?: fun(key: string) }): POBUICopyDialog
---@field CreatePromptDialog fun(opts?: { name?: string, playSound?: fun(key: string) }): POBUIPromptDialog
---@field CreateMultilinePromptDialog fun(opts?: { name?: string, playSound?: fun(key: string) }): POBUIMultilinePromptDialog

---@class POBUILib
---@field _themeVersion? integer
---@field _widgetsVersion? integer
---@field Theme POBUITheme
---@field Widgets POBUIWidgets

---@type POBUILib
POBUI = POBUI
