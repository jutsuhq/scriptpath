import Foundation

/// Text for the onboarding demo, and in debug builds a sample library.
enum DemoScripts {
    static let onboarding = String(localized: """
    Hi, I'm reading this from a script. The text follows my voice, so I can look at the lens instead of the words.
    """)

    /// Read by the simulated voice in the onboarding demo, which goes off-script after the first sentence.
    static let howItWorks = String(localized: """
    Today I'll show you three ways to film without losing your place. First, write the way you talk. Second, look at the lens, not at the words.
    """)

    static let practiceTitle = String(localized: "Your first script")

    /// The script an onboarded user can start with: it reads as a guide to the script format.
    static let practice = String(localized: """
    # Warm-up
    Hi, this is my first take with Scriptpath. I'm looking at the lens, and the text follows my voice. ||
    # Go off-script
    Now I'll stop reading and say something of my own. When I come back to this line, the text continues.
    # Format
    A line that starts with a hash is a section. Back to Section jumps to its start. Two bars make a pause.
    If I stumble, I say the line again and the text catches up.
    """)

    #if DEBUG
    struct Item {
        let title: String
        let body: String
        let takes: Int
    }

    static let all: [Item] = [
        Item(title: "Why your videos sound robotic", body: """
        # Hook
        Most people quit filming because reading a script makes them sound like robots.
        Today I'll show you three ways to fix that. [smile, slow down] ||
        # Body
        First, write the way you talk. *Short sentences* win.
        Second, look at the lens, not at the words. The text sits right under the camera, so nobody can tell.
        Third, don't stop when you stumble. Say it again, and the script waits for you.
        # Close
        Try it on your next video, and tell me how it went.
        """, takes: 3),
        Item(title: "Product launch: Lumen 2", body: """
        # Intro
        This is Lumen 2. It's lighter, brighter, and it lasts all day.
        We rebuilt the hinge from scratch, so it opens with one finger. ||
        # Details
        The battery is twenty percent larger, and it charges in forty minutes.
        """, takes: 1),
        Item(title: "Why I switched to a 4-day week", body: """
        Two years ago I was working sixty hours and getting less done. This is what changed, and what I'd do differently.
        """, takes: 0)
    ]
    #endif
}
