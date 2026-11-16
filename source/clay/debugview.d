/// The Clay debug view: an element tree and inspector, drawn on the right side of the layout.
module clay.debugview;

import clay.layout;
import clay.types;
import std.conv : to;

package void renderDebugView()
{
    const initialRootsLength = context.treeRoots.length;
    const initialElementsLength = context.layoutElements.length;
    const scrollY = scrollOffset(id("Clay__DebugViewOuterScrollPane")).y;
    const pointer = context.pointer.position;
    int highlightedRow = pointer.y < context.layoutDimensions.height - 300
        ? cast(int)((pointer.y - scrollY) / rowHeight) - 1 : -1;
    if (pointer.x < context.layoutDimensions.width - debugViewWidth)
    {
        highlightedRow = -1;
    }

    ElementDeclaration debugView = {
        layout: {
            sizing: {
                fixed(debugViewWidth), fixed(context.layoutDimensions.height)
            },
            layoutDirection: LayoutDirection.topToBottom
        }, floating: {
            zIndex: 32765, attachPoints: {
                element: AttachPoint.leftCenter, parent: AttachPoint.rightCenter
            },
            attachTo: AttachTo.root, clipTo: ClipTo.attachedParent
        }, border: {
            color: color3, width: {bottom: 1}
        }
    };
    element(id("Clay__DebugView"), debugView, {
        ElementDeclaration header = {
            layout: {
                sizing: {grow(), fixed(rowHeight)}, padding: {
                    outerPadding, outerPadding, 0, 0
                }, childAlignment: {
                    y: AlignY.center
                }
            }, backgroundColor: color2
        };
        element(header, {
            text("Clay Debug Tools", infoText);
            spacer();
            ElementDeclaration closeButton = {
                layout: {
                    sizing: {fixed(rowHeight - 10), fixed(rowHeight - 10)}, childAlignment: {
                        AlignX.center, AlignY.center
                    }
                }, backgroundColor: Color(217,
                91, 67, 80), cornerRadius: CornerRadius.all(4), border: {
                    color: Color(217, 91, 67, 255), width: BorderWidth.outside(1)
                }
            };
            element(id(debugViewCloseButton), closeButton, {
                text("x", debugText(color4));
            });
        });
        separator();

        auto scrollPaneId = id("Clay__DebugViewOuterScrollPane");
        ElementDeclaration scrollPane = {
            layout: {sizing: {grow(), grow()}}, clip: {
                horizontal: true, vertical: true, childOffset: scrollOffset(scrollPaneId)
            }
        };
        element(scrollPaneId, scrollPane, {
            ElementDeclaration paneBackground = {
                layout: {
                    sizing: {grow(), grow()}, layoutDirection: LayoutDirection.topToBottom
                },
                backgroundColor: (initialElementsLength + initialRootsLength) % 2 == 0 ? color2
                : color1
            };
                element(paneBackground, {
                    auto panelContentsId = id("Clay__DebugViewPaneOuter");
                    ElementDeclaration panelContents = {
                        layout: {sizing: {grow(), grow()}}, floating: {
                            zIndex: 32766, pointerCaptureMode: PointerCaptureMode.passthrough,
                            attachTo: AttachTo.parent, clipTo: ClipTo.attachedParent
                        }
                    };
                    ElementList list;
                    element(panelContentsId, panelContents, {
                        ElementDeclaration listDeclaration = {
                            layout: {
                                sizing: {grow(), grow()}, padding: {
                                    outerPadding, outerPadding, 0, 0
                                },
                                layoutDirection: LayoutDirection.topToBottom
                            }
                        };
                        element(listDeclaration, {
                            list = renderElementList(initialRootsLength, highlightedRow);
                        });
                    });
                    ElementDeclaration widthHolder = {
                        layout: {
                            sizing: {
                                width: fixed(item(panelContentsId.id)
                                .layoutElement.dimensions.width)
                            },
                            layoutDirection: LayoutDirection.topToBottom
                        }
                    };
                    element(widthHolder);
                    foreach (row; 0 .. list.rowCount)
                    {
                        Color rowColor = row == list.selectedRowIndex
                        ? selectedRowColor : row % 2 == 0 ? color2 : color1;
                        if (row == highlightedRow)
                        {
                            rowColor.r *= 1.25f;
                            rowColor.g *= 1.25f;
                            rowColor.b *= 1.25f;
                        }
                        ElementDeclaration rowDeclaration = {
                            layout: {
                                sizing: {grow(), fixed(rowHeight)},
                                layoutDirection: LayoutDirection.topToBottom
                            },
                                backgroundColor: rowColor
                        };
                            element(rowDeclaration);
                        }
                    });
                });
                separator();
                auto selected = item(context.debugSelectedElementId);
                if (selected.layoutElement)
                {
                    renderSelectedElement(selected);
                }
                else
                {
                    renderWarnings();
                }
            });
        }

    private:

        enum rowHeight = 30;
        enum ushort outerPadding = 10;
        enum ushort indentWidth = 16;
        enum color1 = Color(58, 56, 52, 255);
        enum color2 = Color(62, 60, 58, 255);
        enum color3 = Color(141, 133, 135, 255);
        enum color4 = Color(238, 226, 231, 255);
        enum selectedRowColor = Color(102, 80, 78, 255);
        enum highlightColor = Color(168, 66, 28, 100);
        enum nameConfig = TextConfig(color4, 0, 16, 0, 0, WrapMode.none);
        enum infoText = debugText(color4, WrapMode.none);
        enum infoTitle = debugText(color3, WrapMode.none);

        enum ConfigLabel : string
        {
            background = "Background",
            radius = "Radius",
            text = "Text",
            floating = "Floating",
            clip = "Scroll",
            border = "Border",
        }

        Color labelColor(ConfigLabel label)
        {
            final switch (label)
            {
            case ConfigLabel.background:
                return Color(243, 134, 48, 255);
            case ConfigLabel.radius:
                return Color(239, 148, 157, 255);
            case ConfigLabel.text:
                return Color(105, 210, 231, 255);
            case ConfigLabel.floating:
                return Color(250, 105, 0, 255);
            case ConfigLabel.clip:
                return Color(242, 196, 90, 255);
            case ConfigLabel.border:
                return Color(108, 91, 123, 255);
            }
        }

        TextConfig debugText(Color color, WrapMode wrapMode = WrapMode.words)
        {
            return TextConfig(color, 0, 16, 0, 0, wrapMode);
        }

        /// Emits one text element per part; numbers are shown as integers.
        void texts(Parts...)(TextConfig config, Parts parts)
        {
            foreach (part; parts)
            {
                static if (is(typeof(part) : const(char)[]))
                {
                    text(part, config);
                }
                else
                {
                    text((cast(int) part).to!string, config);
                }
            }
        }

        void row(Parts...)(Parts parts)
        {
            element(ElementDeclaration.init, { texts(infoText, parts); });
        }

        void spacer()
        {
            ElementDeclaration declaration = {layout: {sizing: {width: grow()}}};
            element(declaration);
        }

        void separator()
        {
            ElementDeclaration declaration = {
                layout: {sizing: {grow(), fixed(1)}}, backgroundColor: color3
            };
            element(declaration);
        }

        ElementDeclaration badge(Color color)
        {
            ElementDeclaration declaration = {
                layout: {padding: {8, 8, 2, 2}}, backgroundColor: Color(color.r,
                    color.g, color.b, 90), cornerRadius: CornerRadius.all(4), border: {
                    color: color, width: BorderWidth.outside(1)
                }
            };
            return declaration;
        }

        void configLabel(ConfigLabel label, bool offscreen = false)
        {
            element(badge(label.labelColor), {
                text(label, debugText(offscreen ? color3 : color4));
            });
        }

        void elementName(ElementId elementId, TextConfig config)
        {
            text(elementId.label, config);
            if (elementId.offset != 0)
            {
                texts(config, " (", elementId.offset, ")");
            }
        }

        struct ElementList
        {
            int rowCount;
            int selectedRowIndex;
        }

        ElementList renderElementList(size_t initialRootsLength, int highlightedRow)
        {
            ElementList list;
            uint highlightedElementId = 0;

            void renderNode(int index)
            {
                // Copies: declaring the debug elements appends to context.layoutElements.
                const current = context.layoutElements[index];
                if (highlightedRow == list.rowCount)
                {
                    if (context.pointer.state == PointerState.pressedThisFrame)
                    {
                        context.debugSelectedElementId = current.id;
                    }
                    highlightedElementId = current.id;
                }
                auto data = item(current.id);
                const offscreen = isOffscreen(data.boundingBox);
                const collapsed = data.collapsed;
                const collision = data.collision;
                const elementId = data.elementId;
                if (context.debugSelectedElementId == current.id)
                {
                    list.selectedRowIndex = list.rowCount;
                }
                const nameText = offscreen ? debugText(color3) : nameConfig;
                ElementDeclaration outer = {
                    layout: {
                        sizing: {height: fixed(rowHeight)}, childGap: 6, childAlignment: {
                            y: AlignY.center
                        }
                    }
                };
                element(id("Clay__DebugView_ElementOuter", current.id), outer, {
                    if (!current.isTextElement && current.children.length > 0)
                    {
                        ElementDeclaration collapse = {
                            layout: {
                                sizing: {fixed(16), fixed(16)}, childAlignment: {
                                    AlignX.center, AlignY.center
                                }
                            },
                            cornerRadius: CornerRadius.all(4), border: {
                                color: color3, width: BorderWidth.outside(1)
                            }
                        };
                            element(id("Clay__DebugView_CollapseElement", current.id), collapse, {
                                text(collapsed ? "+" : "-", debugText(color4));
                            });
                        }
                    else
                        {
                            ElementDeclaration dotOuter = {
                                layout: {
                                    sizing: {fixed(16), fixed(16)}, childAlignment: {
                                        AlignX.center, AlignY.center
                                    }
                                }
                            };
                            element(dotOuter, {
                                ElementDeclaration dot = {
                                    layout: {sizing: {fixed(8), fixed(8)}}, backgroundColor: color3,
                                    cornerRadius: CornerRadius.all(2)
                                };
                                    element(dot);
                                });
                            }
                            void notice(string message, Color borderColor)
                            {
                                ElementDeclaration declaration = {
                                    layout: {padding: {8, 8, 2, 2}}, border: {
                                        color: borderColor, width: BorderWidth.outside(1)
                                    }
                                };
                                element(declaration, {
                                    text(message, debugText(color3));
                                });
                            }

                            if (collision)
                            {
                                notice("Duplicate ID", Color(177, 147, 8, 255));
                            }
                            if (offscreen)
                            {
                                notice("Offscreen", color3);
                            }
                            if (elementId.label.length > 0)
                            {
                                element(ElementDeclaration.init, {
                                    elementName(elementId, nameText);
                                });
                            }
                            if (current.isTextElement)
                            {
                                configLabel(ConfigLabel.text, offscreen);
                                return;
                            }
                            const config = &current.config;
                            if (config.backgroundColor.a > 0)
                            {
                                configLabel(ConfigLabel.background, offscreen);
                            }
                            if (config.cornerRadius != CornerRadius.init)
                            {
                                configLabel(ConfigLabel.radius, offscreen);
                            }
                            if (config.floating.attachTo != AttachTo.none)
                            {
                                configLabel(ConfigLabel.floating, offscreen);
                            }
                            if (config.clip.horizontal || config.clip.vertical)
                            {
                                configLabel(ConfigLabel.clip, offscreen);
                            }
                            if (config.border.width.any)
                            {
                                configLabel(ConfigLabel.border, offscreen);
                            }
                        });

                        if (current.isTextElement)
                        {
                            // The text contents, as a non-interactive row below the element.
                            list.rowCount++;
                            ElementDeclaration textRow = {
                                layout: {
                                    sizing: {height: fixed(rowHeight)}, childAlignment: {
                                        y: AlignY.center
                                    }
                                }
                            };
                            element(textRow, {
                                ElementDeclaration indent = {
                                    layout: {
                                        sizing: {width: fixed(indentWidth + 16)}
                                    }
                                };
                                element(indent);
                                const contents = current.text;
                                texts(nameText, `"`, contents.length > 40
                                ? contents[0 .. 40] : contents);
                                if (contents.length > 40)
                                {
                                    text("...", nameText);
                                }
                                text(`"`, nameText);
                            });
                        }
                        list.rowCount++;
                        if (current.isTextElement || current.children.length == 0)
                        {
                            return;
                        }

                        ElementDeclaration indentOuter = {
                            layout: {padding: {left: 8}}
                        };
                        ElementDeclaration indentLine = {
                            layout: {padding: {left: indentWidth}}, border: {
                                color: color3, width: {left: 1}
                            }
                        };
                        ElementDeclaration childList = {
                            layout: {
                                layoutDirection: LayoutDirection.topToBottom
                            }
                        };
                        element(indentOuter, {
                            element(indentLine, {
                                element(childList, {
                                    if (!collapsed)
                                    {
                                        foreach (childIndex; current.children)
                                        {
                                            renderNode(childIndex);
                                        }
                                    }
                                });
                            });
                        });
                    }

                    foreach (rootIndex, root; context.treeRoots[0 .. initialRootsLength])
                    {
                        if (rootIndex > 0)
                        {
                            ElementDeclaration emptyRowOuter = {
                                layout: {
                                    sizing: {width: grow()}, padding: {
                                        left: indentWidth / 2
                                    }
                                }
                            };
                            element(id("Clay__DebugView_EmptyRowOuter",
                            cast(uint) rootIndex), emptyRowOuter, {
                                ElementDeclaration emptyRow = {
                                    layout: {sizing: {grow(), fixed(rowHeight)}}, border: {
                                        color: color3, width: {top: 1}
                                    }
                                };
                                element(id("Clay__DebugView_EmptyRow",
                                cast(uint) rootIndex), emptyRow);
                            });
                            list.rowCount++;
                        }
                        renderNode(root.layoutElementIndex);
                    }

                    if (context.pointer.state == PointerState.pressedThisFrame)
                    {
                        const collapseButton = id("Clay__DebugView_CollapseElement").baseId;
                        foreach_reverse (over; context.pointerOverIds)
                        {
                            if (over.baseId == collapseButton)
                            {
                                auto toggled = item(over.offset);
                                toggled.collapsed = !toggled.collapsed;
                                break;
                            }
                        }
                    }

                    if (highlightedElementId)
                    {
                        ElementDeclaration highlight = {
                            layout: {sizing: {grow(), grow()}}, floating: {
                                parentId: highlightedElementId, zIndex: 32767, pointerCaptureMode: PointerCaptureMode
                                .passthrough, attachTo: AttachTo.elementWithId
                            }
                        };
                        element(id("Clay__DebugView_ElementHighlight"), highlight, {
                            ElementDeclaration rectangle = {
                                layout: {sizing: {grow(), grow()}}, backgroundColor: highlightColor
                            };
                            element(id("Clay__DebugView_ElementHighlightRectangle"), rectangle);
                        });
                    }
                    return list;
                }

                void sizingTexts(SizingAxis sizing)
                {
                    text(sizing.type.screamingCase, infoText);
                    if (sizing.type == SizingType.percent)
                    {
                        texts(infoText, "(", sizing.min * 100, "%)");
                        return;
                    }
                    text("(", infoText);
                    const bounded = sizing.max != float.max;
                    if (sizing.min != 0)
                    {
                        texts(infoText, "min: ", sizing.min);
                        if (bounded)
                        {
                            text(", ", infoText);
                        }
                    }
                    if (bounded)
                    {
                        texts(infoText, "max: ", sizing.max);
                    }
                    text(")", infoText);
                }

                void colorRow(Color color)
                {
                    ElementDeclaration declaration = {
                        layout: {childAlignment: {y: AlignY.center}}
                    };
                    element(declaration, {
                        texts(infoText, "{ r: ", color.r, ", g: ", color.g,
                        ", b: ", color.b, ", a: ", color.a, " }");
                        ElementDeclaration gap = {
                            layout: {sizing: {width: fixed(10)}}
                        };
                        element(gap);
                        ElementDeclaration swatch = {
                            layout: {
                                sizing: {
                                    fixed(rowHeight - 8), fixed(rowHeight - 8)
                                }
                            },
                            backgroundColor: color, cornerRadius: CornerRadius.all(4), border: {
                                color: color4, width: BorderWidth.outside(1)
                            }
                        };
                            element(swatch);
                        });
                    }

                    ElementDeclaration attributeSection()
                    {
                        ElementDeclaration declaration = {
                            layout: {
                                padding: {outerPadding, outerPadding, 8, 8}, childGap: 8,
                                layoutDirection: LayoutDirection.topToBottom
                            }
                        };
                        return declaration;
                    }

                    void attributeSection(scope void delegate() children)
                    {
                        element(attributeSection(), children);
                    }

                    void attributeSection(ElementId elementId, scope void delegate() children)
                    {
                        element(elementId, attributeSection(), children);
                    }

                    /// The clay.h spelling of an enum member: `leftTop` becomes `LEFT_TOP`.
                    string screamingCase(E)(E value)
                    {
                        import std.ascii : isUpper;
                        import std.string : toUpper;

                        string result;
                        foreach (character; value.to!string)
                        {
                            if (character.isUpper)
                            {
                                result ~= '_';
                            }
                            result ~= character;
                        }
                        return result.toUpper;
                    }

                    void renderSelectedElement(HashMapItem* selected)
                    {
                        auto selectedElement = selected.layoutElement;
                        const selectedId = selected.elementId;
                        const box = selected.boundingBox;
                        ElementDeclaration panel = {
                            layout: {
                                sizing: {grow(), fixed(300)}, layoutDirection: LayoutDirection
                                    .topToBottom
                            },
                            backgroundColor: color2, clip: {vertical: true}, border: {
                                    color: color3, width: {betweenChildren: 1}
                                }
                        };
                        auto panelId = id("Clay__DebugViewElementInfoPanel");
                        panel.clip.childOffset = scrollOffset(panelId);
                        element(panelId, panel, {

                            ElementDeclaration title = {
                                layout: {
                                    sizing: {grow(), fixed(rowHeight + 8)}, padding: {
                                        outerPadding, outerPadding, 0, 0
                                    },
                                    childAlignment: {y: AlignY.center}
                                }
                            };
                            element(title, {
                                text("Element Configuration", infoText);
                                spacer();
                                if (selectedId.label.length != 0)
                                {
                                    elementName(selectedId, infoTitle);
                                }
                            });

                            attributeSection({
                                ElementDeclaration layoutBadge = badge(Color(200, 200, 200, 255));
                                layoutBadge.backgroundColor.a = 120;
                                element(layoutBadge, {
                                    text("Layout", debugText(color4));
                                });
                                text("Bounding Box", infoTitle);
                                row("{ x: ", box.x, ", y: ", box.y, ", width: ",
                                box.width, ", height: ", box.height, " }");
                                if (selectedElement.isTextElement)
                                {
                                    return;
                                }
                                const layout = selectedElement.config.layout;
                                text("Layout Direction", infoTitle);
                                text(layout.layoutDirection.screamingCase, infoText);
                                text("Sizing", infoTitle);
                                element(ElementDeclaration.init, {
                                    text("width: ", infoText);
                                    sizingTexts(layout.sizing.width);
                                });
                                element(ElementDeclaration.init, {
                                    text("height: ", infoText);
                                    sizingTexts(layout.sizing.height);
                                });
                                text("Padding", infoTitle);
                                element(id("Clay__DebugViewElementInfoPadding"),
                                ElementDeclaration.init, {
                                    with (layout.padding)
                                    {
                                        texts(infoText, "{ left: ", left, ", right: ", right,
                                        ", top: ", top, ", bottom: ", bottom, " }");
                                    }
                                });
                                text("Child Gap", infoTitle);
                                texts(infoText, layout.childGap);
                                text("Child Alignment", infoTitle);
                                row("{ x: ", layout.childAlignment.x.screamingCase,
                                ", y: ", layout.childAlignment.y.screamingCase, " }");
                            });

                            if (selectedElement.isTextElement)
                            {
                                const textConfig = selectedElement.textConfig;
                                attributeSection({
                                    configLabel(ConfigLabel.text);
                                    text("Font Size", infoTitle);
                                    texts(infoText, textConfig.fontSize);
                                    text("Font ID", infoTitle);
                                    texts(infoText, textConfig.fontId);
                                    text("Line Height", infoTitle);
                                    text(textConfig.lineHeight == 0
                                    ? "auto" : textConfig.lineHeight.to!string, infoText);
                                    text("Letter Spacing", infoTitle);
                                    texts(infoText, textConfig.letterSpacing);
                                    text("Wrap Mode", infoTitle);
                                    text(textConfig.wrapMode.screamingCase, infoText);
                                    text("Text Alignment", infoTitle);
                                    text(textConfig.textAlignment.screamingCase, infoText);
                                    text("Text Color", infoTitle);
                                    colorRow(textConfig.textColor);
                                });
                                return;
                            }

                            const config = selectedElement.config;
                            attributeSection(id("Clay__DebugViewElementInfoSharedBody"), {
                                element(badge(ConfigLabel.background.labelColor), {
                                    text("Color & Radius", debugText(color4));
                                });
                                if (config.backgroundColor.a > 0)
                                {
                                    text("Background Color", infoTitle);
                                    colorRow(config.backgroundColor);
                                }
                                if (config.cornerRadius != CornerRadius.init)
                                {
                                    text("Corner Radius", infoTitle);
                                    with (config.cornerRadius)
                                    {
                                        ElementDeclaration declaration = {
                                            layout: {
                                                childAlignment: {
                                                    y: AlignY.center
                                                }
                                            }
                                        };
                                        element(declaration, {
                                            texts(infoText, "{ topLeft: ", topLeft,
                                            ", topRight: ", topRight, ", bottomLeft: ",
                                            bottomLeft, ", bottomRight: ", bottomRight, " }");
                                        });
                                    }
                                }
                            });
                            const floating = config.floating;
                            if (floating.attachTo != AttachTo.none)
                            {
                                attributeSection({
                                    configLabel(ConfigLabel.floating);
                                    text("Offset", infoTitle);
                                    row("{ x: ", floating.offset.x, ", y: ",
                                    floating.offset.y, " }");
                                    text("Expand", infoTitle);
                                    row("{ width: ", floating.expand.width,
                                    ", height: ", floating.expand.height, " }");
                                    text("z-index", infoTitle);
                                    texts(infoText, floating.zIndex);
                                    text("Parent", infoTitle);
                                    text(item(floating.parentId).elementId.label, infoText);
                                    text("Attach Points", infoTitle);
                                    row("{ element: ", floating.attachPoints.element.screamingCase, ", parent: ",
                                    floating.attachPoints.parent.screamingCase, " }");
                                    text("Pointer Capture Mode", infoTitle);
                                    text(floating.pointerCaptureMode == PointerCaptureMode.passthrough
                                    ? "PASSTHROUGH" : "NONE", infoText);
                                    text("Attach To", infoTitle);
                                    text(floating.attachTo.screamingCase, infoText);
                                    text("Clip To", infoTitle);
                                    text(floating.clipTo.screamingCase, infoText);
                                });
                            }
                            if (config.clip.horizontal || config.clip.vertical)
                            {
                                attributeSection({
                                    configLabel(ConfigLabel.clip);
                                    text("Vertical", infoTitle);
                                    text(config.clip.vertical.to!string, infoText);
                                    text("Horizontal", infoTitle);
                                    text(config.clip.horizontal.to!string, infoText);
                                });
                            }
                            if (config.border.width.any)
                            {
                                attributeSection(id("Clay__DebugViewElementInfoBorderBody"), {
                                    configLabel(ConfigLabel.border);
                                    text("Border Widths", infoTitle);
                                    with (config.border.width)
                                    {
                                        row("{ left: ", left, ", right: ", right,
                                        ", top: ", top, ", bottom: ", bottom, " }");
                                    }
                                    text("Border Color", infoTitle);
                                    colorRow(config.border.color);
                                });
                            }
                        });
                    }

                    void renderWarnings()
                    {
                        auto paneId = id("Clay__DebugViewWarningsScrollPane");
                        ElementDeclaration scrollPane = {
                            layout: {
                                sizing: {grow(), fixed(300)}, childGap: 6,
                                layoutDirection: LayoutDirection.topToBottom
                            },
                            backgroundColor: color2, clip: {
                                    horizontal: true, vertical: true,
                                    childOffset: scrollOffset(paneId)
                                }
                        };
                        element(paneId, scrollPane, {
                            ElementDeclaration header = {
                                layout: {
                                    sizing: {height: fixed(rowHeight)}, padding: {
                                        outerPadding, outerPadding, 0, 0
                                    },
                                    childGap: 8, childAlignment: {
                                        y: AlignY.center
                                    }
                                }
                            };
                            element(id("Clay__DebugViewWarningItemHeader"), header, {
                                text("Warnings", infoText);
                            });
                            ElementDeclaration topBorder = {
                                layout: {sizing: {grow(), fixed(1)}},
                                backgroundColor: Color(200, 200, 200, 255)
                            };
                                element(id("Clay__DebugViewWarningsTopBorder"), topBorder);
                            });
                        }
