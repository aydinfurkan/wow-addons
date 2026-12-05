# HordeSense

## [v2.0.0](https://github.com/aydinfurkan/HordeSense/tree/v2.0.0) (2026-12-03)
[Full Changelog](https://github.com/aydinfurkan/HordeSense/compare/v1.6.0...v2.0.0) [Previous Releases](https://github.com/aydinfurkan/HordeSense/releases)

- v1.7.0: Graveyard (pixel-art graves, kills/deaths, levels 1-100) (#10)  
    * Graveyard: pixel-art graves of the Horde players you fought, levels 1-100  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: killer from the death recap, honor-kill counter, /hs gy debug  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: killing blows from PARTY\_KILL, enemy deaths from UNIT\_DIED, no killer guess when several targeted me  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: growing field (big graves to dots), assists, Kills/Killed by pages, visiting, counter button, resizable  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: minimal header (kills, assists, deaths, visit), surprise reveal of new decorations, no chat by default  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Add graveyard design idea mock-up generator  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: class emblems beside each named and half-size grave  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: open with Shift + left-click on the counter; remove the bar button  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: header is the score (K, D, A, KDA); the gate opens on hover and its click opens the paged lists  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: remove the level progress bar  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Counter tooltip: mention Shift + left-click for the graveyard  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard options: Test chat line button  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: remove the chat line option and the options test buttons  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: an era every 10 levels (big set piece, sky mood, bigger reveal)  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: design review - era order and scene, moon phases, grave materials, badge, bone throne, nemesis slot, visit candles/rivals/class counts  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: never count a death as killed by myself; recap killer must be an enemy player; remove a self grave  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: show each player's guild in the tooltip and the lists  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: leave myself out of the visit list  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard: match myself in the visit list more loosely (spaces, realm, same unit)  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Graveyard review: hide pending reveals until shown, stop mood blending when done, idle tick early-out, rate-limit visit answers, never add myself as a kill  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    * Recently seen: default 30 seconds (old 60 s default moves to 30 once)  
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>  
    Claude-Session: https://claude.ai/code/session\_01QW4Goaz3Uf1m4tLd9HTJtk  
    ---------  
    Co-authored-by: Claude <noreply@anthropic.com>  