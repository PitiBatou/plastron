# RikuGame: plastron on the Anbernic RG ARC-S

This is the `arc-s` branch of plastron, part of RikuGame (陸亀,
"tortoise"), a port of TortOS, diatom and plastron to the Anbernic RG ARC-S
(Rockchip RK3566). It adds a third device beside the GKD Pixel 2 and the
TrimUI Brick: `buildroot/configs/arcs_defconfig`, `buildroot/board/arcs/`
(kernel config and patches, ROCKNIX's bootloader, the card layout, the
system's scripts), and `scripts/update-arcs-card.sh` and
`scripts/deploy-arcs-boot.sh`. `make arcs` builds its card image.

## About this project

RikuGame was built with AI assistance throughout: the code, kernel and build
changes were written by AI coding agents (Anthropic's Claude, via Claude
Code), working under my direction. I chose the approach, made the design
decisions, and tested every change on real hardware, but I did not write the
code by hand, and it has not been reviewed line by line by an experienced
developer.

RikuGame is an unofficial personal port. It is not affiliated with or
endorsed by Eric Reinsmidt (TortOS, diatom, plastron), the ROCKNIX team, or
Anbernic. Please don't report RikuGame problems to them; their projects
aren't responsible for changes made here.

## Credits

plastron is Eric Reinsmidt's (https://github.com/ericreinsmidt/plastron).
The ARC-S's kernel config, patches and bootloader come from ROCKNIX and its
contributors (and JELOS before them); each patch keeps its author's headers.
`THIRD-PARTY.md` (its "Anbernic RG ARC-S" section) has the licenses and
sources, and the RikuGame workspace's `CREDITS.md` names every patch author
and upstream project.
