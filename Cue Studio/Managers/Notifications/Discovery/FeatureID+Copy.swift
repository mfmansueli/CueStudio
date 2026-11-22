//
//  FeatureID+Copy.swift
//  Cue Studio
//

import Foundation

/// The words that introduce each tool: the notification (title and line) and the introduction in the app (the tool's name, one clear
/// benefit, and what it uses). Benefit first; the creator's choice in every line. Nothing about how anyone looks: Skin is a finish the
/// creator may choose, each of its controls starting at zero.
nonisolated extension FeatureID {
    var notificationTitle: String {
        switch self {
        case .myCueVoice: String(localized: "Make Cue’s drafts sound like you")
        case .importWriting: String(localized: "Show Cue how you write")
        case .ideas: String(localized: "Not sure what to record?")
        case .logbook: String(localized: "Catch an idea before it’s gone")
        case .voiceFollowing: String(localized: "A teleprompter that waits for you")
        case .cleanUp: String(localized: "Let Clean up find the pauses")
        case .autoCaptions: String(localized: "For viewers with the sound off")
        case .captionTranslation: String(localized: "Your captions, in another language")
        case .studioVoice: String(localized: "A clearer sound for your voice")
        case .skinSmoothing: String(localized: "A finishing touch, only if you want it")
        case .backgrounds: String(localized: "Blur or change what’s behind you")
        case .covers: String(localized: "Give your video a cover")
        case .layers: String(localized: "Show examples while you speak")
        case .voiceOver: String(localized: "Tell the story over your edit")
        case .remoteControl: String(localized: "Your teleprompter, from across the room")
        case .safeZones: String(localized: "See where each app puts its buttons")
        case .yourUniverse: String(localized: "Your universe is taking shape")
        }
    }

    var notificationBody: String {
        switch self {
        case .myCueVoice: String(localized: "A few questions in My Cue Voice, and drafts start from how you talk.")
        case .importWriting: String(localized: "Import my writing: paste texts you wrote, and drafts pick up your phrasing.")
        case .ideas: String(localized: "Ideas for your topics suggests angles. Nothing is written until you pick one.")
        case .logbook: String(localized: "Catch it now in the Logbook. Write it later.")
        case .voiceFollowing: String(localized: "With Voice Following, the text moves when you speak and waits when you pause.")
        case .cleanUp: String(localized: "It marks pauses and repeats in your take. You choose what goes.")
        case .autoCaptions: String(localized: "Auto captions turns your voice into captions you can edit word by word.")
        case .captionTranslation: String(localized: "Pick a language and Translated captions adds it next to your originals.")
        case .studioVoice: String(localized: "Studio Voice treats your take’s sound. Listen first, then choose a level.")
        case .skinSmoothing:
            String(
                localized: "Skin has Smooth, Face light and Anti-shine. Each one starts at zero.",
                comment: "Discovery notification body (Skin); never about anyone's looks"
            )
        case .backgrounds: String(localized: "Background can blur or swap the scene behind you, right in the editor.")
        case .covers: String(localized: "In Cover, pick a frame, add a title and save it to Photos with your video.")
        case .layers: String(localized: "With Photo or video, add a photo or clip over your take as you talk.")
        case .voiceOver: String(localized: "Narrate over your edit with Voice-over. It records only when you tap.")
        case .remoteControl: String(localized: "Run the teleprompter from another iPhone or iPad with Remote Control.")
        case .safeZones: String(localized: "Safe zone shows where TikTok, Reels and Shorts cover your video as you record.")
        case .yourUniverse: String(localized: "Every video you share becomes a star there. See how yours light up.")
        }
    }

    /// The introduction's title: the tool's own name.
    var name: String {
        switch self {
        case .myCueVoice: String(localized: "My Cue Voice")
        case .importWriting: String(localized: "Import my writing")
        case .ideas: String(localized: "Ideas for your topics")
        case .logbook: String(localized: "Logbook")
        case .voiceFollowing: String(localized: "Voice Following")
        case .cleanUp: String(localized: "Clean up")
        case .autoCaptions: String(localized: "Auto captions")
        case .captionTranslation: String(localized: "Translated captions")
        case .studioVoice: String(localized: "Studio Voice")
        case .skinSmoothing: String(localized: "Skin", comment: "Video editor toolbar: opens Skin (smooths the skin, lights the face, takes off shine)")
        case .backgrounds: String(localized: "Background")
        case .covers: String(localized: "Cover")
        case .layers: String(localized: "Photo or video")
        case .voiceOver: String(localized: "Voice-over")
        case .remoteControl: String(localized: "Remote Control")
        case .safeZones: String(localized: "Safe zone")
        case .yourUniverse: String(localized: "Your universe")
        }
    }

    /// The one benefit the introduction promises.
    var benefit: String {
        switch self {
        case .myCueVoice: String(localized: "Scripts that sound more like you. A few questions, and you can change any answer.")
        case .importWriting: String(localized: "Show Cue something you wrote, and it learns how you put things.")
        case .ideas: String(localized: "Ideas for the topics you make videos about. Nothing is written until you pick one.")
        case .logbook: String(localized: "Save an idea before it disappears, and develop it later.")
        case .voiceFollowing: String(localized: "Read at your own pace: the text moves when you speak and waits when you pause.")
        case .cleanUp: String(localized: "Find pauses and repetitions. You choose what stays.")
        case .autoCaptions: String(localized: "Drafted from your voice, so people can follow muted.")
        case .captionTranslation: String(localized: "Your captions in another language, next to the originals.")
        case .studioVoice: String(localized: "Explore a clearer sound for your voice. Nothing changes until you choose a level.")
        case .skinSmoothing:
            String(
                localized: "Smoother skin, a soft light on the face or less shine, if you want them. Each starts at zero and you choose how much.",
                comment: "Discovery introduction's benefit (Skin); never about anyone's looks"
            )
        case .backgrounds: String(localized: "Blur or change the background behind you.")
        case .covers: String(localized: "Choose the first image that introduces your video.")
        case .layers: String(localized: "Show examples while you speak: add a photo or a clip over your video.")
        case .voiceOver: String(localized: "Record a narration over your edit. Nothing records until you press the button.")
        case .remoteControl: String(localized: "Start, pause and scroll the teleprompter from another iPhone or iPad.")
        case .safeZones: String(localized: "See where TikTok, Reels and Shorts put their buttons while you record.")
        case .yourUniverse: String(localized: "See how the videos you share are shaping your universe.")
        }
    }
}
