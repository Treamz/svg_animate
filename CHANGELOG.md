## Unreleased

* Honours `keyPoints` and `keyTimes` on `<animateMotion>`. They were ignored,
  so an element that was meant to pause halfway, or to cover the first tenth
  of a path in half the time, moved at an even pace instead. Each key point is
  now reached at its key time, including when `calcMode` is left at the
  default, which Chrome does and the spec says paced should not. A list that
  does not fit, or a key point outside 0 to 1, does not run, as in Chrome.
  `keyTimes` on their own, with no `keyPoints`, are still ignored. Between key
  points the path is sampled densely, so the motion follows the curve rather
  than cutting the chord. `calcMode="spline"` reaches the key points on time
  and moves linearly between them; `keySplines` are not applied yet.

## 0.8.1

* Takes a motion path's heading from the curve's tangent rather than from a
  flattened chord. Cubics still flatten for position and arc length, but each
  chord remembers its source curve so the sample can differentiate it.
  Arriving and leaving a closed join used to straddle the real tangent by
  several degrees either side — about -95.52 and -84.48 against -90 on the
  orbit track — and the rotation advanced in steps wherever two samples shared
  a chord. Lines are unchanged: a line's chord is already its tangent.

* Getting started names the version being published. It still read
  `svg_animate: ^0.6.0`, and below 1.0.0 a caret constraint pins the minor, so
  anyone who copied that line resolved to 0.6.x and missed every release since.
  The release writes the line from the version it has just named, which is the
  only moment that number is known, so it cannot fall behind again.

* Stops telling a reader to look elsewhere for `d` morphing. The comparison
  still named it, with filters and `<script>`, as a reason to pick
  full_svg_flutter. Morphing of `d` has been in since 0.8.0. Filters beyond
  blur, offset and merge, and `<script>`, are still reasons to look there.
  That sentence comes from the other package's description, not from running it.

## 0.8.0

* Morphs `d`. Path data was held as a single keyword, so an animated `d` kept
  its first shape until the very end of each step and a looping morph never
  left it, which reported `neverChanges`. Two paths with the same commands now
  blend number by number, whether each is written absolute or relative, and an
  arc's flags switch halfway, as SVG 2 defines and Chrome draws. Paths whose
  commands differ switch halfway through the step. line-md grows bars and
  opens shapes this way in 428 of its icons. Against Chrome at six frame times
  of 372 of them, frames that match went from 187 to 295 of 2232 on their own,
  and from 806 to 1017 together with the dash offset change. Most of what still
  differs in those icons is opacity inside a `<mask>`, which the compiler
  draws opaque.

* Switches a value that cannot be interpolated halfway through each step,
  instead of at its end. SVG and CSS both put the switch there, and Chrome
  draws it there: `visibility` animated from `hidden` to `visible` over a
  second now shows at half a second, not at the end.

* Keeps translucency inside a `<mask>`. `vector_graphics` turns a mask into
  coverage by the luminance of each pixel's colour and ignores its alpha, so
  white at 30% opacity covered fully: a mask that fades in with
  `fill-opacity` was fully on from its first frame, and the antialiased edge
  of every shape in a mask was hard. Each luminance mask now gets an opaque
  black backing under its content, which is the same mask by SVG's definition,
  luminance times alpha, and leaves every pixel opaque with its coverage in its
  colour. line-md uses masks in 470 icons. Against Chrome at six frame times
  of 447 of them, frames that match went from 71 to 460 of 2682 on their own,
  and from 765 to 2326 together with the dash offset and `d` changes. `mask-type="alpha"` masks are left as they were.
* Applies a shape's own `opacity` to a stroke it inherits. The compiler folds a
  shape's `opacity` into its paint, and for the stroke only when the shape
  names its own stroke colour, so a path that took its stroke from a group drew
  at full strength whatever its `opacity` said. Icon sets hide a path with
  `opacity="0"` until a `<set>` shows it, and those paths were there from the
  first frame. The inherited stroke, and any inherited `stroke-opacity`, is now
  written onto such a shape in each frame. Against Chrome at six frame times of
  every line-md icon with an offset, frames that match went from 6383 to 6721
  of 7002 together with the dash offset, `d` and mask changes; none got worse.
* Starts a `to` animation of an attribute the element does not set from that
  attribute's initial value. With nothing to start from, the animation was
  dropped: a `<circle>` with no `r` grown in by `<animate attributeName="r"
  to="4"/>`, which is how line-md draws dots and pupils, never appeared. The
  geometry attributes now start from 0 and the opacities from 1, as Chrome
  draws them. Inherited properties still start from the nearest ancestor that
  sets them. 93 line-md icons change, `discord` among them, which drew one
  still frame before. Against Chrome, together with the dash offset, `d`, mask
  and inherited stroke changes, the 905 line-md icons whose length this leaves
  alone match at 5385 of 5430 frames where they matched at 5199, and the 262
  that now run longer, because their last parts finally play, match at all
  1572 of their frames.
* Does not run an animation whose `keyTimes` do not fit its values: not one
  per value, not starting at 0, going backwards, outside 0 to 1, or, for
  values that blend, not ending at 1. SMIL puts such an animation in error and
  Chrome does not run it. These `keyTimes` were replaced with evenly spaced
  ones and the animation played motion the file never had: the needle of
  line-md's compass icons, whose `keyTimes` go back from 0.8 to 0.3, turned
  where Chrome holds it still.

* Reads `transform-origin` written as an attribute, as SVG 2 allows and
  Chrome draws it. Only the CSS property was read, so an element with
  `transform-origin="0.74px 14.15px"` scaled about the corner of the picture;
  line-md's soundcloud bars grew from the top of the icon instead of from
  their middle. Together with the other open changes, line-md now matches
  Chrome at 5415 of 5430 frames of the icons whose length does not change,
  where it matched at 5385.

## 0.7.0

* Stops reporting filters that are drawn. `vector_graphics_compiler` 1.3.6,
  which needs Flutter 3.41, draws `feGaussianBlur`, `feOffset` and `feMerge`,
  and an app on a current Flutter resolves it — but `droppedFilter` went on
  saying that no filter is drawn, so a blur plainly on the screen was reported
  as missing, and the README said the same. Whether a filter is drawn is now
  asked of the compiler the app actually resolved, one kind of primitive at a
  time: two encodes of a sixteen-pixel picture per kind, about 0.2 ms in a debug
  build. A filter it draws is not reported. One it leaves out is reported with
  the primitives that cause it, such as the `feFlood` and `feColorMatrix` in the
  drop shadows design tools export, since the compiler leaves out the whole of a
  filter when it does not draw every primitive in it. On a Flutter older than
  3.41 the message also says what upgrading would draw.
* The example's sample of a filter that is left out is a coloured glow now,
  since the plain blur it used to be is drawn.
* Plays animations that start one another. A `begin` naming the begin or the
  end of another animation, such as `begin="0;dot3.end+0.25s"`, was read as its
  first time and the rest dropped, and an animation whose `begin` held only such
  a reference was dropped entirely, without a diagnostic. That is how most
  loaders are built: of the 46 icons in svg-spinners, 24 do it, and 23 of those
  played one pass and stopped, with most of their dots never moving. `begin`
  lists are now resolved for the whole document when it is compiled — several
  times, the begin or end of another animation plus or minus an offset, and
  `restart` — and a chain that restarts itself loops on the period it makes,
  3-dots-bounce on 1.05 s. Checked against Chrome frame by frame: after the first
  loop, 107 of 107 sampled frames of those 24 spinners match it, up from 17, and
  948 of 948 frames of the 158 Meteocons icons that use such chains, up from
  859. In the first loop a chain whose runs overlap its own period shows its
  settled pattern rather than its warm-up, which is the one known difference.
  Documents without such `begin` values compile exactly as before.
* When several animations of one attribute take turns, the one whose run began
  last now wins, as SMIL specifies. This only changes documents with the
  restarting chains above, where a frozen value left by an earlier run used to
  win over a later animation written before it.
* Draws `stroke-dashoffset`, and `pathLength` with it. `vector_graphics_compiler`
  reads the offset and never uses it, so the usual way of drawing a path on, a
  dash as long as the path slid along it by animating the offset, compiled to
  one frame repeated and reported `neverChanges`. 1167 of line-md's 1233 icons
  animate this way, as do the wind icons in Meteocons and many hand-written
  SVGs. The dashes are now cut before the compiler sees them, with its own
  dasher run on a pattern already moved by the offset, and written into each
  frame as plain path data. The pattern also starts again at every subpath, as
  browsers draw it, where the compiler ran it on from the last one; line-md's
  icons that draw two strokes in one path rely on that. Compared with Chrome at
  six moments of each of those 1167 icons, 4611 of 7002 frames now match where
  791 did, and 599 icons match at all six where none did. What still differs is
  almost all morphing of `d` and opacity inside a `<mask>`, which this does not
  touch. The 28 Meteocons wind icons that drew one still frame now move, and
  match Chrome at 222 of 240 frames where they matched at 119. A dash array
  with no offset is laid out the same way: the compiler measures a curve as its
  chord, so dots along an arc drifted, which line-md's `downloading` and
  `uploading` show. Where it applies it costs compile time: line-md went from
  3.9 s to 4.7 s in one measurement.

* Starts an animation with no `from` at the value an inherited property takes
  from its parent. Only the element's own attribute was read, so a path
  animated `to="0"` under a group that sets `stroke-dashoffset`, or a mask path
  faded `to="1"` under a group that sets `fill-opacity`, found nothing to start
  from and the animation was dropped without a word. Icon sets write it that
  way: in line-md the fade in `map-marker-multiple-alt-filled` now plays, and
  the document is 0.8 s long instead of 0.4 s, as in a browser.

## 0.6.3

* Reads `offset-rotate` the way CSS defines it. Its keywords were compared
  letter for letter and the angle's unit was thrown away, so `AUTO` was not
  recognised as a keyword at all — the element quietly stopped following its
  path — and `0.5turn` turned it by half a degree instead of half a turn.
  Keywords are now matched without regard to case, `rad`, `grad` and `turn` are
  converted to degrees, and the angle may be written before the keyword as well
  as after it, which the grammar has always allowed. Angle units are
  case-insensitive in `transform` for the same reason.

## 0.6.2

* Lets go of a compile that was evicted while it was still running. `clear` and
  `evict` emptied the cache and left a compile already under way alone, so it
  finished, stored itself, and was handed out as current. Two things stood on
  that: a hot reload evicts and loads again so an edited SVG shows, and the
  cache clears itself when the system asks for memory back. Reloading while the
  first compile was still going brought back the animation from before the edit,
  and memory given back under pressure was handed straight back.

* Reports what the server actually answered. The network loader returned the
  response body whatever the status, so a 404 whose body is an HTML page
  surfaced as `Bad state: Invalid SVG data` and a 500 as an XML parser error —
  the file was never reached, and the developer was sent to look at the file.
  Anything outside 2xx now throws a `ClientException` naming the status and the
  address.

* Stops `neverChanges` claiming that the values changed. They do not always: an
  animation given a single value, or told to begin after it ends, never writes
  anything, and the message still opened by saying the values moved and only the
  drawing did not. Where the cause is one of the two known ones it is still
  named exactly; where it is not, both possibilities are offered instead of the
  wrong one.

## 0.6.1

* Says which version to depend on. Getting started still read
  `svg_animate: ^0.3.2`, and below 1.0.0 a caret constraint pins the minor, so
  anyone who copied that line resolved to 0.3.8 and nothing since. Nothing in
  the code changed for this; the README and the description on pub.dev come from
  whatever version is published, which is why it needs one.

* Opens the package description with "Animated SVG", which is the phrase people
  search for and which it did not contain. Searching pub.dev for `animated svg`
  put this package ninth, while `smil` put it second — a word only somebody who
  already knows the format would type.

## 0.6.0

* Holds still when the platform asks for less motion. Somebody who finds
  movement uncomfortable turns Reduce Motion on in their system settings, which
  reaches Flutter as `MediaQuery.disableAnimationsOf`, and nothing in this
  package read it: the animation played anyway. A picture now loads as usual,
  draws its first frame and starts no ticker. Pass `respectReduceMotion: false`
  for an animation that carries information rather than decorating, since a
  still spinner reads as a frozen app. Only starting on its own is given up; a
  controller told to play plays either way.

  This also gives a widget test a way to settle. A looping animation never
  does, so `pumpAndSettle` on a screen carrying one times out and says nothing
  about which widget kept it awake; wrapping it in a `MediaQuery` that asks for
  less motion holds the first frame. The README has both.

* Stops an element that follows a motion path from spinning once every loop.
  A heading comes from `atan2`, which answers in (-180, 180], so it jumps by
  almost a whole turn the moment the direction of travel crosses 180 degrees —
  which is whenever the element is moving leftwards. Keyframes are interpolated
  linearly, so the step either side of that jump read as "turn 356 degrees back
  the other way" rather than "carry on turning four", and the element spun
  through most of a revolution in a fraction of a second. Whole turns are now
  added so that a run of headings stays continuous; the orientation each
  keyframe describes is unchanged. Affects `rotate="auto"` and
  `rotate="auto-reverse"` on `<animateMotion>` and `offset-rotate: auto` on a
  CSS motion path. Any closed path was hit once a loop, since a closed path's
  heading winds a whole turn and so has to cross the seam somewhere.

* Takes the heading of a motion path from a segment that has one. A segment with
  no length has no direction, and `atan2(0, 0)` answers zero rather than saying
  so, which pointed a tracking element to the right for as long as a sample sat
  there. Such segments come from the `Z` of a path whose last curve already
  ended where it started, and from the move between two subpaths.
* Reads every spelling of `offset-rotate`. The keyword was inferred from a minus
  sign anywhere in the value, so `auto -30deg` was mistaken for a reversal and
  turned the element 150 degrees instead of -30. `reverse <angle>` was not
  recognised at all and lost both the reversal and the heading, arriving as a
  plain fixed angle.

## 0.5.1

* Lets the shared cache go when the system asks for memory back. Flutter throws
  away every decoded image at that point; compiled animations are the larger
  half of what this package holds — megabytes rather than kilobytes — and
  nothing was letting go of them, so an app that had been pushed into the
  background sat on all of it while the system looked for something to reclaim.
  A picture that is already on screen holds its own frames and goes on playing;
  it pays again only if it is rebuilt.

## 0.5.0

* Names what was animated when an animation draws the same picture every frame,
  and says which layer dropped it. `neverChanges` said only that something the
  renderer could not express was animated, which sends somebody back to read the
  whole file. It now lists the attributes, and for the two known cases says
  where each one goes wrong: an animated `d` never reaches the frames, because
  path data is not a value this package interpolates, while an animated
  `stroke-dashoffset` reaches them correctly and is dropped by
  `vector_graphics`, which carries no dash offset. The dash offset case also
  carries the way round it — animating `stroke-dasharray` from `0 L` to `L 0`
  draws a path on and does compile.

* Adds a diagnostic for a `clip-path` over `<text>`. The clip does not reach the
  letters: they are drawn in full whatever it says, so a wipe or a reveal over
  text stays fully drawn from the first frame to the last, with every value
  changing as it should and nothing to report. Clipping shapes works, so the
  same effect over shapes, or the text converted to paths, both compile.

* Recompiles an animation when the app is hot reloaded, so that editing an SVG
  and reloading shows the edit. An animation is cached under what identifies its
  source — an asset's name, a file's path — and never under its contents, so a
  file that had changed on disk went on finding the animation compiled from what
  it used to say, and only a full restart cleared it. Flutter has the same
  problem with images and solves it the same way round: `PaintingBinding.evict`
  throws away every decoded image when an asset changes. Debug builds only;
  there is no hot reload to serve in a release build and recompiling there would
  be pure cost.

* Adds a diagnostic for an animation that compiled to more than 4 MB. It says
  how large it is, over how many frames, how many of those are different
  pictures, and which of `frameRate` and `maxFrames` changes it. Compiling is
  where this package spends, and the bill arrives as memory, as a slow first
  frame, or on the web as a frozen tab — none of which points back at the SVG
  that caused it. `SvgAnimateDiagnosticKind` gains a value, so a `switch` over
  it that was exhaustive is not any more.

## 0.4.0

* Adds `speed` and `reverse` to `AnimatedSvgController`. Playback could be
  started, paused and seeked, but only ever ran forwards and only ever at the
  timing the file declares, so showing an animation at half speed meant editing
  the SVG. Neither costs anything: the frames are compiled once and are not
  compiled again, so only how long playback takes to walk through them changes.
  An animation that repeats keeps repeating backwards, which
  `AnimationController.repeat` will not do on its own.

* Tells a controller's listeners that playback has stopped when it stops
  because the animation ran out. `isPlaying` went to false and nothing said so,
  so a play button driven by an `AnimatedSvgController` went on showing a pause
  icon after the animation it drives had finished, until something else happened
  to rebuild it.

* Says what to do about a dropped `<filter>`, where there is something to do.
  `vector_graphics` cannot blur one element inside a picture, but Flutter can
  blur the picture, and `AnimatedSvgPicture` already takes an `imageBuilder`. A
  filter that is a single `feGaussianBlur` — which is what an exported glow or
  soft shadow usually is — now reports the `ImageFiltered` that approximates it,
  carrying the `stdDeviation` the file asked for. Anything else, including a
  document that uses more than one filter, goes on saying that nothing can be
  done rather than sending somebody after a substitution that will not look like
  what they asked for.

## 0.3.8

* Adds `precacheAnimatedSvg`, which compiles an animation into the shared cache
  before anything shows it. Compiling is the expensive part of drawing an
  animated SVG and it happened when the picture was first built, so a large
  document showed a placeholder, then a still first frame, and only then moved.
  There was no way to do that work on the screen before, because the key the
  picture looks an animation up under was private and `compileAnimatedSvg`
  compiled without caching. `AnimatedSvgCacheKey` is exported with it, which also
  makes `AnimationCache`'s `[]` and `evict` usable: both take a key, and until
  now there was no way to build one.

## 0.3.7

* Keeps a rounded rectangle's corner radius inside the size it is drawn at. SVG
  clamps a radius larger than half the side it rounds down to half that side, so
  a rect of zero width draws nothing; `vector_graphics_compiler` uses the radius
  as authored, and the two rounded ends cross over one another into a bow tie.
  Anything that grows a rounded bar from nothing showed it — including the
  progress bar in this package's own example and in its README — for as long as
  the bar was narrower than twice its radius. Worth fixing in flutter/packages
  too, where it would also fix still SVGs drawn through `flutter_svg`; the code
  here can only reach what it compiles itself.

## 0.3.6

* Says what an SVG asked for that will not happen, instead of leaving it to be
  deduced. An animation that does not play looks exactly like one that has not
  started: a still picture and no error, whatever the reason. Every compiled
  animation now carries `diagnostics`, and a debug build prints them the first
  time the SVG is compiled. Five things get reported: a document with no
  animation in it, and whether it carries a `<script>` that an editor exported
  its animation into; an animation whose every frame drew the same picture,
  which is what a morphing `d` does; an `<image>` pointing anywhere other than a
  `data:` URI, which the compiler leaves out of every frame without complaining;
  a `<filter>`, which is not drawn; and an animation sampled below the frame
  rate asked for because `maxFrames` would not stretch that far. Set
  `svgAnimateReportDiagnostics` to false to silence the printing.

* Publishes for the web again, and for WebAssembly with it. `dart:io` was
  imported for the file loader's `File`, and an import of it anywhere in the
  library is enough for the whole package to be analysed as not supporting the
  web: pub.dev listed five platforms while the README promised six and described
  what the package does on the sixth. That import now resolves to a stand-in
  where there is no `dart:io`, the way `flutter_svg` does it. Nothing about
  behaviour changes — a web build already compiled — and a file loader still
  cannot be built on the web, because there are still no files there.
* Documents `AnimationCache.maximumSizeBytes`, `currentSizeBytes` and
  `AnimatedSvgFrames.distinctFrameCount` in the README, which went on describing
  the cache as bounded by a count of entries alone: the model 0.3.4 replaced
  precisely because a count says so little about how much memory is held.

## 0.3.5

* Keeps one copy of any frame that repeats, rather than one per sampling point.
  Frames repeat whenever the document holds still — a `<set>`, a discrete
  `calcMode`, a CSS `steps()` timing function, a long gap between keyframes — so
  a one-second blink compiled at the default frame rate held sixty pictures
  where it draws two, and a `steps(4)` slide held sixty where it draws four.
  Nothing changes for an animation whose frames all differ: the compiled size of
  a 450x450 banner is unchanged to the byte, and the extra pass over its 300
  frames does not measurably lengthen its 2.6 s compile.
* Stops playing an animation that never changes what it draws. A document can
  declare an animation the renderer cannot express — a morphing `d`, say — which
  sampled to sixty identical pictures, reported itself as animated, and ran a
  ticker that repainted the same picture for as long as the widget was on
  screen. `AnimatedSvgFrames.isAnimated` now counts pictures rather than
  sampling points, so nothing is started. `distinctFrameCount` reports how many
  there are, next to `frameCount`, which keeps its meaning as the resolution the
  timeline was sampled at.

## 0.3.4

* Bounds the animation cache by how much it is holding and not only by how many
  animations it holds, through `AnimationCache.maximumSizeBytes`, which defaults
  to 20 MiB. The count was the only limit, and how much an animation costs to
  hold has very little to do with how many there are: a spinner compiles to a
  few kilobytes and a banner carrying embedded bitmaps to several megabytes, so
  the default of ten entries was somewhere between 50 KB and 50 MB depending
  entirely on what an app happened to show. An animation larger than the whole
  budget is still kept, alone, rather than refused — refusing it would disable
  the cache for exactly the files whose recompilation is measured in seconds.
  `AnimationCache.currentSizeBytes` reports what is held.

## 0.3.3

* Shows the first frame while the rest are still being compiled, instead of a
  placeholder. Compiling every frame of a long animation is what the wait
  before it appears is made of, and the first frame alone is a fraction of that
  work: a 450x450 banner with embedded bitmaps now puts a picture on screen
  after 189 ms rather than 2.4 s, and starts moving once the rest arrive. The
  extra pass costs about 8% more total work on that file. Pictures waiting on
  the same animation share the first-frame pass between them, and an animation
  that is already compiled skips it altogether.
* Adds `AnimationCache`'s `[]` operator, which reports what is already compiled
  without compiling anything.

## 0.3.2

* Fixes a `@keyframes` rule that declares only `to` sitting still. The missing
  end was filled in from the value the element carried, and an element that
  carried none got the other keyframe instead, so both ends agreed and nothing
  moved. It now falls back to the value the property has outside the animation:
  no rotation for a transform, fully opaque for an opacity. This is how nearly
  every CSS spinner is written — `@keyframes spin { to { transform:
  rotate(360deg) } }` — so it did not turn.

## 0.3.1

* Adds `compileAnimatedSvg`, which compiles an animation without showing it.
  `AnimatedSvgFrames` could report `frameCount` and `compiledByteSize` but there
  was no way to get hold of one, so an SVG that embeds raster images could not
  be measured before choosing a frame rate for it.

## 0.3.0

* Stores what the compiled frames have in common once instead of in every frame.
  Consecutive frames describe the same document with a few numbers changed, and
  anything the SVG embeds sits at the front of each of them unchanged, so the
  run of bytes they all begin with is kept once and rebuilt into a frame when it
  is asked for. On a 450x450 banner carrying five embedded bitmaps this took the
  compiled animation from 27.5 MB to 5.1 MB at the default frame rate, and cost
  0.1 ms per frame change to put back together. SVGs that embed nothing are
  unaffected either way.
* **Breaking:** `AnimatedSvgFrames.frames` is replaced by `frameCount` and
  `frameAt`, since the frames are no longer held whole. `compiledByteSize`
  reports how much memory they take, which is worth checking before raising
  `frameRate` on an image-heavy SVG.


* Decodes an image embedded in an animated SVG once for the whole animation
  instead of once per frame. The renderer namespaces its image cache by the hash
  code of the loader it is handed, and every frame was handing it a different
  one. On a 450x450 banner carrying five embedded bitmaps this took the cost of
  a frame change from 6.8 ms to 1.4 ms, which is what an SVG with no images at
  all costs.

## 0.2.0

* Adds support for CSS motion paths: `offset-path: path(...)` driven by an
  animated `offset-distance`, with `offset-rotate`. This is how SVGator and
  similar tools express movement, so their exports now animate rather than
  scaling and rotating in place.
* Expands a `<use>` that points at an `<image>` into the image itself. The
  renderer loses an image's size when it is reached through a reference and then
  refuses to draw it, which failed the whole picture rather than that one
  element; SVG editors emit this shape whenever an image is placed more than
  once.
* Fixes `offset-distance` and the other `offset-*` properties being written
  back into the compiled markup as presentation attributes, where nothing
  could use them.

## 0.1.0

* Initial release.
