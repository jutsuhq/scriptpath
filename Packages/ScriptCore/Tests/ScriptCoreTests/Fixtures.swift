import ScriptCore
import Foundation

let english = Normalizer(locale: Locale(identifier: "en_US"))

let sample = """
# Hook
Most people quit filming because reading a script makes them sound like robots.
Today I will show you three ways to fix that. ||
# Body
First, write the way you talk. Short sentences win.
Second, look at the lens, not at the words.
"""
