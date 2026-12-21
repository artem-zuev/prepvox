import Foundation

func clockText(_ seconds: Int) -> String {
    Duration.seconds(max(0, seconds)).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
}
