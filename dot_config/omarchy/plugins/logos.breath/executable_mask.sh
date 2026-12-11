#!/bin/bash
# Make the light mask for a wallpaper, one channel per effect:
#   R = the emblem's bright lines inside a soft disc, plus their halo (breath, wave)
#   G = distance from the trunk's foot, 0 at the foot to 1 at three radii (the wave climbs along it,
#       the sky turns around it)
#   B = the sky that may flow: smooth paint only, never the emblem, never a still zone
# and, when a creature is given, <wallpaper>.life.png:
#   R, G = which way and how far each of its pixels moves on an inhale (grey = stays), B = its eye
# and, when petals are given, <wallpaper>.petals.png: three of the painted petals cut out, side by side
# and, when sway is given, <wallpaper>.sway.png: R, G = how far each pixel of a bough swings per radian
#   (grey = stays), a small turn around the point it hangs from; B = how late the gust reaches it
# and, when near is given, <wallpaper>.depth.png: flat plates, 0 = far, 0.5 = the emblem, 0.7 = near things,
#   rising to 1 at the bottom edge (the ground comes toward the viewer); nearer and afloat add plates of their own
# Usage: mask.sh <wallpaper> <centre-x> <centre-y> <radius> [still zones] [creature] [petals] [sway] [near] [nearer] [afloat] [clouds] [bend]
#   centre and radius: the emblem circle, in wallpaper pixels
#   still zones: ImageMagick draw commands in mask pixels (1920x1080) for what must not move
#   creature, in mask pixels: "feet-x feet-y  body-x body-y body-rx body-ry  eye-x eye-y eye-r";
#     the body ellipse swells away from the feet and fades out at its rim
#   petals: three "x,y,size" boxes around painted petals, centre and side in wallpaper pixels
#   sway, in mask pixels: one or more "pivot-x pivot-y  centre-x centre-y rx ry  gain  late": what lies in the
#     ellipse turns around the pivot (where it hangs from the limb, never on the trunk), fading out at
#     the rim; gain makes a short cluster swing as far as a long twig; late = how much later the gust
#     reaches it, as a share of a cycle (0 for the bough itself). Must sit inside a still zone.
#   near: ImageMagick draw commands in mask pixels for what stands in front of the sky. Each plate moves
#     whole, so its edge must lie outside the painted thing, in smooth sky, 20 px or more from it.
#   nearer: "depth% draw commands ; depth% draw commands": parts of the near plates that stand closer still
#     (a bough over the viewer, the creature and the knoll under its feet). They melt into their plate over
#     30 px and never reach past its edge. Next to its plate a step of 10 % is half a pixel: felt, not seen.
#   afloat: "x y r depth%" per thing, in mask pixels: the bright thing inside the circle (a painted leaf in
#     the sky) gets a plate of its own shape. What shows as depth is a thing against open sky, so these do
#     the most. Keep the circle clear of stars, the plate's fade inside the thing's still zone.
#   clouds: "depth% draw commands ; ...": soft plates in the open sky, melting into it over 30 px (a cloud
#     bank nearer than the moon behind it). Keep them low: the sky around them stretches.
#   bend: "pivot-x pivot-y gain late draw commands ; ...", in mask pixels: one leaf whose tip lies in the fade
#     of its sway group and so stands still while the leaf moves. Inside the shape the sway map takes the turn
#     about the pivot at full weight (pivot and gain of the leaf's group; of several groups, the sum of the
#     gains and the pivot weighed by them), so the bend runs on from the stalk through the tip as on its
#     neighbours. The shape's edge melts into the map around it over about 28 px: a tip travels up to 15 px
#     and the sky beside it needs that room to give way without folding. Draw the edge in the sky some 10 px
#     past the tip on the sides it travels toward (wider moves more sky, tighter holds the tip back), and
#     tight where another leaf is near.
# The falling petals (<wallpaper>.petals.png) of 0-moonlight.png were cut from three painted leaves that have since
# been painted out of the sky (boxes "2353,326,230 2214,582,170 1786,1133,150"). The command below passes no petals,
# so that file is left as it is; to make it again, run this with those boxes on a copy of the painting with the leaves.
# The whole of 0-moonlight.png (still: tree + owl + hill, moon, the leaf on a long stalk; the owl; no petals, see above;
# the leaf cluster and the twig of the bough on the left; near: tree + owl + hill, the ground along the bottom;
# nearer: the bough, the owl on its knoll; afloat: nothing, the eight free leaves were painted out and the sky flows
# where they were; clouds: the bank under the moon. In sway, after the cluster and the twig, each leaf of the bough
# turns on its own stalk as well (the groups add up), and so does the leaf that hangs from the trunk on a long
# stalk: a leaf left still beside swaying ones jars; bend: the lowest leaf of the cluster, the leaf on
# the long stalk and the large leaf hanging from the middle of the twig, which turns with the twig and on its own
# stalk, hence gain 3 about a pivot between the two):
#   ./mask.sh ~/.config/omarchy/backgrounds/elune/0-moonlight.png 1293 666 484 \
#     "polygon 0,0 840,0 840,140 460,260 300,410 450,500 450,730 670,865 1010,1080 0,1080 circle 1600,95 1600,205 circle 224,346 224,436" \
#     "367 697  335 590 105 140  397.5 520.6 7" \
#     "" \
#     "440 72  455 150 105 90  2 0   520 62  700 55 205 85  1 0   465 64  512 90 55 42  2.5 0   612 52  645 85 48 45  2 0   670 38  712 45 62 42  1 0   537 38  585 20 55 30  1 0   180 325  215 343 62 45  2.5 .1" \
#     "polygon 0,0 840,0 840,140 460,260 300,410 480,480 490,730 670,865 1010,1080 0,1080 polygon 900,1080 1010,1010 1400,1030 1700,990 1920,900 1920,1080" \
#     "85 polygon 330,0 840,0 840,140 600,200 330,170 ; 80 ellipse 335,590 115,150 0,360 polygon 200,640 480,640 520,760 200,780" \
#     "" \
#     "30 ellipse 1470,225 170,60 0,360" \
#     "440 72 2 0 polygon 391,152 401,152 419,157 424,171 422,188 416,203 404,206 388,212 369,220 363,219 360,205 361,187 364,179 372,168 384,159 ; 180 325 2.5 .1 polygon 200,334 212,326 226,327 242,337 255,351 260,368 264,384 263,393 256,394 238,388 220,384 204,377 193,365 190,352 193,343 ; 581.3 55.3 3 0 polygon 635,77 645,74 658,76 672,84 678,96 678,110 678,126 674,129 656,126 645,128 629,121 618,110 618,101 629,92"
# After changing light.frag: /usr/lib/qt6/bin/qsb --qt6 -o light.frag.qsb light.frag
# After any change here, in Service.qml or to a mask: omarchy restart shell (a running shell keeps what it loaded)
set -euo pipefail
src=$1 cx=$2 cy=$3 r=$4 still=${5:-} creature=${6:-} petals=${7:-} sway=${8:-} near=${9:-} nearer=${10:-} afloat=${11:-} clouds=${12:-} bend=${13:-}
out=~/.local/share/elune-breath/$(basename "$src").mask.png
mkdir -p "$(dirname "$out")"
w=$(magick identify -format %w "$src")
s() { echo $(( $1 * 1920 / w )); }   # wallpaper pixels -> mask pixels
mx=$(s $cx) my=$(s $cy) mr=$(s $r)
magick \
  \( "$src" -colorspace gray -level 55%,92% \
     \( +clone -fill black -colorize 100 -fill white -draw "circle $cx,$cy $cx,$((cy + r))" -blur 0x40 \) \
     -compose multiply -composite \
     \( +clone -blur 0x12 \) \( +clone -blur 0x45 \) -background black -compose screen -flatten -resize 1920x1080! \) \
  \( -size 1920x1080 -define gradient:center=$mx,$((my + mr * 3 / 4)) -define gradient:radii=$((3 * mr)),$((3 * mr)) radial-gradient:black-white \) \
  \( "$src" -resize 1920x1080! -colorspace gray \
     \( +clone -morphology Convolve Sobel:90 \) \( -clone 0 -morphology Convolve Sobel:0 \) -delete 0 \
     -compose plus -composite -evaluate abs 0 -blur 0x4 -level 4%,10% -negate -morphology Erode Disk:9 \
     \( -size 1920x1080 xc:white -fill black -draw "circle $mx,$my $mx,$((my + mr * 117 / 100)) $still" -blur 0x28 \) \
     -compose multiply -composite -blur 0x14 -level 5%,75% \) \
  -combine -alpha off -depth 8 "$out"
echo "$out"

if [ -n "$petals" ]; then
  # a petal is brighter than the sky behind it: its own brightness is its outline, faded out toward the box
  sprites=()
  for box in $petals; do
    IFS=, read -r px py ps <<<"$box"
    sprites+=( \( "$src" -crop "${ps}x${ps}+$((px - ps / 2))+$((py - ps / 2))" +repage -resize 128x128 \
      \( +clone -colorspace gray -level 38%,64% -blur 0x0.8 \
         \( -size 128x128 radial-gradient:white-black -level 12%,45% \) -compose multiply -composite \) \
      -alpha off -compose copyopacity -composite \) )
  done
  magick "${sprites[@]}" -background none +append "${out%.mask.png}.petals.png"
  echo "${out%.mask.png}.petals.png"
fi

if [ -n "$sway" ]; then
  # 16 bits until the end: the groups are added up, and grey must stay exactly grey where nothing moves
  magick -size 1920x1080 -depth 16 xc:gray50 "$out.sx.png"
  cp "$out.sx.png" "$out.sy.png"
  late=()
  set -- $sway
  while [ $# -ge 8 ]; do
    ax=$1 ay=$2 bx=$3 by=$4 brx=$5 bry=$6 gain=$7; late+=( -fill "gray($(awk "BEGIN { print $8 * 100 }")%)" -draw "ellipse $bx,$by $brx,$bry 0,360" ); shift 8
    x0=$((bx - brx - 4)) y0=$((by - bry - 4)); x0=$((x0 < 0 ? 0 : x0)) y0=$((y0 < 0 ? 0 : y0))
    bw=$((bx + brx + 4 - x0)) bh=$((by + bry + 4 - y0))
    rim="ee=hypot((i+$x0-$bx)/$brx,(j+$y0-$by)/$bry); ww=ee<0.55?1:(ee>1?0:0.5+0.5*cos(pi*(ee-0.55)/0.45));"
    # a turn moves a pixel across its arm: (x, y) from the pivot goes toward (-y, x); 800 px per radian = full scale
    magick "$out.sx.png" \( -size ${bw}x$bh -depth 16 xc:black -fx "$rim 0.5-(j+$y0-$ay)*$gain/800*ww" \) \
      -geometry +$x0+$y0 -compose Mathematics -define compose:args=0,1,1,-0.5 -composite "$out.sx.png"
    magick "$out.sy.png" \( -size ${bw}x$bh -depth 16 xc:black -fx "$rim 0.5+(i+$x0-$ax)*$gain/800*ww" \) \
      -geometry +$x0+$y0 -compose Mathematics -define compose:args=0,1,1,-0.5 -composite "$out.sy.png"
  done
  if [ -n "$bend" ]; then
    while read -r -d ';' ax ay gain lt shape; do
      edge=( \( -size 1920x1080 xc:black -fill white -draw "$shape" -blur 0x7 -alpha off \) -compose over -composite )
      magick "$out.sx.png" \( +clone -fx "0.5-(j-$ay)*$gain/800" \) "${edge[@]}" "$out.sx.png"
      magick "$out.sy.png" \( +clone -fx "0.5+(i-$ax)*$gain/800" \) "${edge[@]}" "$out.sy.png"
      # late covers the melting edge too: the beat may only change where nothing moves
      c="gray($(awk "BEGIN { print $lt * 100 }")%)"; late+=( -fill "$c" -stroke "$c" -strokewidth 30 -draw "$shape" )
    done <<<"$bend;"
  fi
  magick "$out.sx.png" "$out.sy.png" \( -size 1920x1080 xc:black "${late[@]}" \) -combine -alpha off -depth 8 "${out%.mask.png}.sway.png"
  rm "$out.sx.png" "$out.sy.png"
  echo "${out%.mask.png}.sway.png"
fi

if [ -n "$near" ]; then
  # the plates reach 20 px past what they hold and fade over the next 40: only smooth sky stretches
  magick \( -size 1920x1080 xc:black -fill white -draw "$near" -morphology Dilate Disk:20 -blur 0x10 \) \
    \( -size 1920x650 xc:'gray(70%)' \( -size 1920x430 gradient:'gray(70%)-white' \) -append \) -compose multiply -composite \
    \( -size 1920x1080 xc:black -fill gray50 -draw "circle $mx,$my $mx,$((my + mr * 117 / 100 + 20))" -blur 0x10 \) \
    -compose lighten -composite -depth 8 "${out%.mask.png}.depth.png"
  plates=()
  if [ -n "$nearer" ]; then
    draw=()
    while read -r -d ';' pct shape; do draw+=( -fill "gray($pct%)" -draw "$shape" ); done <<<"$nearer;"
    plates+=( \( -size 1920x1080 xc:black "${draw[@]}" -blur 0x30 \
      \( -size 1920x1080 xc:black -fill white -draw "$near" -morphology Dilate Disk:20 -blur 0x10 \) -compose multiply -composite \) \
      -compose lighten -composite )
  fi
  if [ -n "$clouds" ]; then
    draw=()
    while read -r -d ';' pct shape; do draw+=( -fill "gray($pct%)" -draw "$shape" ); done <<<"$clouds;"
    plates+=( \( -size 1920x1080 xc:black "${draw[@]}" -blur 0x30 \) -compose lighten -composite )
  fi
  set -- $afloat
  while [ $# -ge 4 ]; do
    plates+=( \( "$src" -resize 1920x1080! -colorspace gray -threshold 38% \
      \( -size 1920x1080 xc:black -fill white -draw "circle $1,$2 $1,$(($2 + $3))" \) -compose multiply -composite \
      -morphology Open Disk:2 -morphology Dilate Disk:15 -blur 0x10 -evaluate multiply "$(awk "BEGIN { print $4 / 100 }")" \) \
      -compose lighten -composite )
    shift 4
  done
  [ ${#plates[@]} -eq 0 ] || magick "${out%.mask.png}.depth.png" "${plates[@]}" -depth 8 "${out%.mask.png}.depth.png"
  echo "${out%.mask.png}.depth.png"
fi

[ -n "$creature" ] || exit 0
read -r ax ay bx by brx bry ex ey er <<<"$creature"
# worked out on a box around the body only (-fx is slow), then set into a grey canvas
x0=$((bx - brx - 4)) y0=$((by - bry - 4)) bw=$((2 * brx + 8)) bh=$((2 * bry + 8))
rim="ee=hypot((i+$x0-$bx)/$brx,(j+$y0-$by)/$bry); ww=ee<0.55?1:(ee>1?0:0.5+0.5*cos(pi*(ee-0.55)/0.45));"
magick -size 1920x1080 xc:gray50 \
  \( -size ${bw}x$bh xc:black -fx "$rim 0.5+(i+$x0-$ax)/400*ww" \) -geometry +$x0+$y0 -composite "$out.r.png"
magick -size 1920x1080 xc:gray50 \
  \( -size ${bw}x$bh xc:black -fx "$rim 0.5+(j+$y0-$ay)/400*ww" \) -geometry +$x0+$y0 -composite "$out.g.png"
magick "$out.r.png" "$out.g.png" \
  \( -size 1920x1080 xc:black -fill white -draw "circle $ex,$ey $ex,$(awk "BEGIN { print $ey + $er }")" -blur 0x1.5 \) \
  -combine -alpha off -depth 8 "${out%.mask.png}.life.png"
rm "$out.r.png" "$out.g.png"
echo "${out%.mask.png}.life.png"
