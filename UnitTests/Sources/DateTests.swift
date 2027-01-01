//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Foundation
import Testing

struct DateTests {
    /// What time it is in these tests, so that they check the same on every day and at every hour: the first and last days of a year, the days
    /// around the first one that is more than 6 days into it, one in the middle, and just after midnight and just before.
    nonisolated static let moments = [
        DateComponents(year: 2026, month: 1, day: 1, hour: 0, minute: 30),
        DateComponents(year: 2026, month: 1, day: 1, hour: 12),
        DateComponents(year: 2026, month: 1, day: 7, hour: 12),
        DateComponents(year: 2026, month: 1, day: 8, hour: 0, minute: 30),
        DateComponents(year: 2026, month: 1, day: 8, hour: 12),
        DateComponents(year: 2026, month: 7, day: 15, hour: 12),
        DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 30),
        DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 30)
    ]
    
    let calendar = Calendar.current
    
    @Test(arguments: DateTests.moments)
    func minimalDateFormatting(moment: DateComponents) throws {
        let now = try #require(calendar.date(from: moment))
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = try #require(calendar.date(byAdding: .day, value: -1, to: startOfToday))
        
        let today = try #require(calendar.date(byAdding: DateComponents(hour: 9, minute: 30), to: startOfToday))
        #expect(today.formattedMinimal(now: now) == today.formatted(date: .omitted, time: .shortened))
        
        let yesterday = try #require(calendar.date(byAdding: .hour, value: 1, to: startOfYesterday))
        #expect(yesterday.formattedMinimal(now: now) == "Yesterday")
        
        let nearYesterday = try #require(calendar.date(byAdding: DateComponents(hour: -10), to: today))
        #expect(nearYesterday.formattedMinimal(now: now) == "Yesterday")
        
        let threeDaysAgo = try #require(calendar.date(byAdding: .day, value: -3, to: startOfToday))
        #expect(threeDaysAgo.formattedMinimal(now: now) == threeDaysAgo.formatted(.dateTime.weekday(.wide)))
        
        let sometimeInTheLastYear = try #require(calendar.date(byAdding: .month, value: -10, to: startOfToday))
        #expect(sometimeInTheLastYear.formattedMinimal(now: now) == sometimeInTheLastYear.formatted(.dateTime.day().month()))
        
        let theMillennium = try #require(calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)))
        #expect(theMillennium.formattedMinimal(now: now) == theMillennium.formatted(.dateTime.year().day().month()))
    }
    
    @Test
    func expirationDateFormatting() throws {
        // Within 24 hours → show time only
        let in23Hours = try #require(calendar.date(byAdding: .hour, value: 23, to: .now))
        #expect(in23Hours.formattedExpiration() == in23Hours.formatted(date: .omitted, time: .shortened))
        
        // Just over the 24h boundary → show day and month
        let in25Hours = try #require(calendar.date(byAdding: .hour, value: 25, to: .now))
        #expect(in25Hours.formattedExpiration() == in25Hours.formatted(.dateTime.day().month()))
        
        // Several months away → show day and month
        let inSixMonths = try #require(calendar.date(byAdding: .month, value: 6, to: .now))
        #expect(inSixMonths.formattedExpiration() == inSixMonths.formatted(.dateTime.day().month()))
        
        // More than a year away → show year only
        let inTwoYears = try #require(calendar.date(byAdding: .year, value: 2, to: .now))
        #expect(inTwoYears.formattedExpiration() == inTwoYears.formatted(.dateTime.year()))
    }
    
    @Test(arguments: DateTests.moments)
    func dateSeparatorFormatting(moment: DateComponents) throws {
        let now = try #require(calendar.date(from: moment))
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = try #require(calendar.date(byAdding: .day, value: -1, to: startOfToday))
        
        let today = try #require(calendar.date(byAdding: DateComponents(hour: 9, minute: 30), to: startOfToday))
        #expect(today.formattedDateSeparator(now: now) == "Today")
        
        let yesterday = try #require(calendar.date(byAdding: .hour, value: 1, to: startOfYesterday))
        #expect(yesterday.formattedDateSeparator(now: now) == "Yesterday")
        
        let nearYesterday = try #require(calendar.date(byAdding: DateComponents(hour: -10), to: today))
        #expect(nearYesterday.formattedDateSeparator(now: now) == "Yesterday")
        
        let threeDaysAgo = try #require(calendar.date(byAdding: .day, value: -3, to: startOfToday))
        #expect(threeDaysAgo.formattedDateSeparator(now: now) == threeDaysAgo.formatted(.dateTime.weekday(.wide)))
        
        let theMillennium = try #require(calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)))
        #expect(theMillennium.formattedDateSeparator(now: now) == theMillennium.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
    }
    
    @Test
    func dateSeparatorForTheStartOfTheYear() throws {
        let startOfTheYear = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        
        func separator(month: Int, day: Int, hour: Int = 12, minute: Int = 0) throws -> String {
            let now = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)))
            return startOfTheYear.formattedDateSeparator(now: now)
        }
        
        // In the first week it is one of the last days, like any other.
        #expect(try separator(month: 1, day: 1, hour: 0, minute: 30) == "Today")
        #expect(try separator(month: 1, day: 2, hour: 0, minute: 30) == "Yesterday")
        #expect(try separator(month: 1, day: 7, hour: 23, minute: 30) == startOfTheYear.formatted(.dateTime.weekday(.wide)))
        
        // From then on it has its day and month, and no year until the next one.
        let dayAndMonth = startOfTheYear.formatted(.dateTime.weekday(.wide).day().month(.wide))
        #expect(try separator(month: 1, day: 8, hour: 0, minute: 30) == dayAndMonth)
        #expect(try separator(month: 7, day: 15) == dayAndMonth)
        #expect(try separator(month: 12, day: 31, hour: 23, minute: 30) == dayAndMonth)
    }
    
    /// The app gives no `now`, so there it is the real one.
    @Test
    func formattingWithTheRealTime() throws {
        let now = Date.now
        #expect(now.formattedMinimal() == now.formatted(date: .omitted, time: .shortened))
        #expect(now.formattedDateSeparator() == "Today")
        
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        #expect(yesterday.formattedMinimal() == "Yesterday")
        #expect(yesterday.formattedDateSeparator() == "Yesterday")
        
        let threeDaysAgo = try #require(calendar.date(byAdding: .day, value: -3, to: now))
        #expect(threeDaysAgo.formattedMinimal() == threeDaysAgo.formatted(.dateTime.weekday(.wide)))
        #expect(threeDaysAgo.formattedDateSeparator() == threeDaysAgo.formatted(.dateTime.weekday(.wide)))
    }
}
