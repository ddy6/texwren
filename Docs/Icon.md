# TeXWren icon

The [source illustration](../Resources/TeXWren.png) depicts a male superb fairy-wren standing on a pen stroke. It was created with OpenAI’s built-in image generation tool. The build uses the saved PNG, so it needs no image service or API key.

[The Swift icon packager](../Scripts/Icon.swift) clips the artwork to the macOS tile, adds the shadow and writes ten standard and high-resolution representations to `TeXWren.icns` in the application bundle. To inspect all sizes after building, run the following command from the repository root with a new output directory.

```sh
iconutil -c iconset .build/TeXWren.app/Contents/Resources/TeXWren.icns -o .build/TeXWren.iconset
```

## Original artwork prompt

> Create a single full-bleed square 1:1 original icon artwork for TeXWren, a quiet native Mac writing app. A striking minimalist male superb fairy-wren (Malurus cyaneus) in breeding plumage in crisp left-facing profile, small pointed black beak, glossy black eye with a single pinpoint catchlight, brilliant sky-blue crown and large oval blue cheek patch separated by a black eye stripe, black throat bib, warm ivory rounded belly, dark inky blue wing with a restrained turquoise accent. The bird has the iconic very long narrow alert tail, cocked UP nearly vertically at the right, gently curved like a calligraphic pen stroke. Poised on one beautifully tapered gently curving light aquamarine underline that suggests a single stroke of ink, tiny simplified dark feet. Make the silhouette instantly legible and large, an expressive emblem with confident continuous shapes and spare subtle gradients. Think elegant, geometric, refined vector illustration in just a few broad shapes, no contour outlines, no texture, no intricate feather detail. Background fills the entire canvas cleanly to all four edges with a rich luminous teal gradient, slightly brighter turquoise teal at top left to dark petrol teal at bottom right, enough contrast to clearly separate the dark bird. Balanced centered composition with the complete bird and underline occupying the central 78 percent of the canvas, generous even clear margins. Flat square artwork only. No type or letters, no borders, no rounded corners, no icon frame or drop shadow, no outside padding, no scenery or extra objects. The macOS mask will be applied separately.
