//
//  PersonEdge.swift
//  Cue Studio
//

import CoreImage

/// The edge of someone cut out of their room and put over a plain color. The pixels around hair and shoulders hold the room's light
/// too: a light wall leaves a bright line round them over a darker color, where a photo or a blur hides it. Each pixel of the soft edge
/// is told apart into the person's color and the room's, both read close by, and loses the room's part. It only ever gets darker, and
/// never darker than the person's own color there, than the new color, or by more light than the room had: the color can't bite into a
/// shirt, a light color changes nothing, and someone lit from behind in a dark room keeps their light.
nonisolated enum PersonEdge {
    /// How far around a pixel the two colors are read, on a frame 1080 points across its short side.
    private static let reach: CGFloat = 14

    /// The person alone, clear around them, the room's light out of their edge; nil when Core Image can't (the plain cutout stands in).
    static func cutOut(_ image: CIImage, mask: CIImage, over color: CIImage) -> CIImage? {
        guard let kernels else { return nil }
        let extent = image.extent
        let sigma = reach * min(extent.width, extent.height) / 1080
        // The colors around are read on a smaller copy: they have no detail to lose, and a 4K frame costs little more than a small one.
        let shrink = max(1, sigma / 2)
        let small = CGRect(
            x: extent.minX / shrink, y: extent.minY / shrink, width: (extent.width / shrink).rounded(.up), height: (extent.height / shrink).rounded(.up)
        )
        let down = CGAffineTransform(scaleX: 1 / shrink, y: 1 / shrink)
        let picture = image.clampedToExtent().transformed(by: down).cropped(to: small)
        let outline = mask.clampedToExtent().transformed(by: down).cropped(to: small)
        /// The picture blurred counting only where the mask goes from `black` to `white`, its alpha how much of it there was.
        func around(from black: CGFloat, to white: CGFloat) -> CIImage? {
            kernels.share.apply(extent: small, arguments: [picture, outline, black, white])?
                .clampedToExtent().applyingGaussianBlur(sigma: sigma / shrink).cropped(to: small)
                .clampedToExtent().transformed(by: CGAffineTransform(scaleX: shrink, y: shrink)).cropped(to: extent)
        }
        // The mask reaches a few pixels into the room, so its lower half counts as room.
        guard let person = around(from: 0.9, to: 1), let room = around(from: 0.5, to: 0) else { return nil }
        return kernels.clean.apply(extent: extent, arguments: [image, mask, person, room, color])
    }

    /// One kernel per step, instead of some twenty filters a frame: a fifth of the time for the same picture. Never changed once made.
    private static let kernels: (share: CIColorKernel, clean: CIColorKernel)? = {
        guard let made = try? CIKernel.kernels(withMetalString: source),
              let share = made.first(where: { $0.name == "edgeShare" }) as? CIColorKernel,
              let clean = made.first(where: { $0.name == "edgeClean" }) as? CIColorKernel
        else { return nil }
        return (share, clean)
    }()

    private static let source = """
    #include <CoreImage/CoreImage.h>
    using namespace metal;
    extern "C" { namespace coreimage {

    // The picture weighted by the mask, stretched so that `black` counts nothing and `white` fully.
    [[stitchable]] float4 edgeShare(sample_t image, sample_t mask, float black, float white) {
        float weight = clamp((mask.r - black) / (white - black), 0.0, 1.0);
        return float4(image.rgb * weight, weight);
    }

    [[stitchable]] float4 edgeClean(sample_t image, sample_t mask, sample_t person, sample_t room, sample_t color) {
        float cover = clamp(mask.r, 0.0, 1.0);
        float share = clamp(cover * 2.0 - 1.0, 0.0, 1.0);
        // Blurred with their weights: divided by what was gathered. A fortieth of it is enough to trust.
        float3 own = person.rgb / max(person.a, 0.0001);
        float3 wall = room.rgb / max(room.a, 0.0001);
        float known = clamp(person.a * 40.0, 0.0, 1.0) * clamp(room.a * 40.0, 0.0, 1.0);
        // The person's color, plus what is left of the pixel once the mix of the two that the mask says is taken away.
        float3 unmixed = own + share * (image.rgb - mix(wall, own, share));
        float3 darkest = max(max(own, color.rgb), image.rgb - wall);
        float3 clean = min(image.rgb, max(darkest, unmixed));
        return float4(mix(image.rgb, clean, known) * cover, cover);
    }

    }}
    """
}
