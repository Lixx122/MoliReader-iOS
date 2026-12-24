import SwiftUI

struct StatsView: View {
    @Environment(AppStore.self) private var store
    @State private var selectedDayIndex: Int = 6

    private var todayStat: DailyStat {
        let key = AppStore.todayKey()
        return store.dailyStats[key] ?? DailyStat(dateKey: key, readSeconds: 0, pageTurns: 0)
    }

    private var last7Days: [(label: String, minutes: Int, turns: Int)] {
        let cal = Calendar.current
        let df = DateFormatter()
        df.dateFormat = "E"
        df.locale = Locale(identifier: "zh_CN")
        return (0..<7).map { offset in
            let d = cal.date(byAdding: .day, value: -(6 - offset), to: Date()) ?? Date()
            let key = AppStore.todayKey(for: d)
            let stat = store.dailyStats[key]
            return (df.string(from: d), (stat?.readSeconds ?? 0) / 60, stat?.pageTurns ?? 0)
        }
    }

    private var last28DaysIntensity: [Double] {
        let cal = Calendar.current
        return (0..<28).map { offset in
            let d = cal.date(byAdding: .day, value: -(27 - offset), to: Date()) ?? Date()
            let key = AppStore.todayKey(for: d)
            let mins = Double((store.dailyStats[key]?.readSeconds ?? 0) / 60)
            return min(1.0, mins / Double(max(1, store.settings.dailyGoalMinutes)))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("阅读统计")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(MoliTheme.inkPrimary)
                    Text("纯本地记录 · 专注你的每一分钟阅读")
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.inkSecondary)
                }
                .padding(.top, 8)

                // Today Hero Card + Daily Goal Stepper
                let todayMins = todayStat.readSeconds / 60
                let goal = max(5, store.settings.dailyGoalMinutes)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("今日阅读时长")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                store.settings.dailyGoalMinutes = max(10, store.settings.dailyGoalMinutes - 5)
                                store.save()
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            Text("目标 \(goal) 分")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white)
                            Button {
                                store.settings.dailyGoalMinutes = min(180, store.settings.dailyGoalMinutes + 5)
                                store.save()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                    }

                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text("\(todayMins)")
                            .font(.system(size: 42, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("分钟")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        HStack(spacing: 16) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(store.currentStreakDays) 天")
                                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text("连续阅读")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(todayStat.pageTurns) 次")
                                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text("今日翻页")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }
                    ProgressView(value: min(1.0, Double(todayMins) / Double(goal)))
                        .tint(.white)
                }
                .padding(20)
                .background(
                    LinearGradient(colors: [MoliTheme.crimson, MoliTheme.crimsonDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )

                // Interactive 7-Day Bar Chart
                VStack(alignment: .leading, spacing: 14) {
                    let days = last7Days
                    let safeIdx = min(max(0, selectedDayIndex), max(0, days.count - 1))
                    HStack {
                        Text("近 7 日阅读趋势")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(MoliTheme.inkPrimary)
                        Spacer()
                        if days.indices.contains(safeIdx) {
                            Text("\(days[safeIdx].label)：\(days[safeIdx].minutes) 分钟 · \(days[safeIdx].turns) 页")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(MoliTheme.crimson)
                        }
                    }

                    let maxMin = max(10, days.map(\.minutes).max() ?? 10)
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(Array(days.enumerated()), id: \.offset) { idx, item in
                            let isSelected = idx == safeIdx
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) { selectedDayIndex = idx }
                            } label: {
                                VStack(spacing: 6) {
                                    Text("\(item.minutes)")
                                        .font(.system(size: 10, weight: isSelected ? .bold : .medium).monospacedDigit())
                                        .foregroundStyle(isSelected ? MoliTheme.crimson : MoliTheme.inkSecondary)
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? MoliTheme.crimson : (item.minutes > 0 ? MoliTheme.crimson.opacity(0.45) : MoliTheme.crimsonSoft))
                                        .frame(height: max(8, CGFloat(item.minutes) / CGFloat(maxMin) * 90))
                                    Text(item.label)
                                        .font(.system(size: 11, weight: isSelected ? .bold : .regular))
                                        .foregroundStyle(isSelected ? MoliTheme.crimson : MoliTheme.inkSecondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(TactileButtonStyle(scale: 0.96, haptic: false))
                        }
                    }
                }
                .padding(18)
                .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 20))

                // 28-Day Crimson Heatmap
                VStack(alignment: .leading, spacing: 12) {
                    Text("近 28 天阅读热力图")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MoliTheme.inkPrimary)

                    let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
                    LazyVGrid(columns: cols, spacing: 6) {
                        ForEach(Array(last28DaysIntensity.enumerated()), id: \.offset) { _, val in
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(val == 0 ? MoliTheme.canvasLight : MoliTheme.crimson.opacity(0.2 + val * 0.8))
                                .frame(height: 24)
                        }
                    }
                }
                .padding(18)
                .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 20))

                // Per-book Distribution
                VStack(alignment: .leading, spacing: 12) {
                    Text("单书阅读分布")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MoliTheme.inkPrimary)

                    ForEach(store.books) { book in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(book.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(MoliTheme.inkPrimary)
                                Text("进度 \(Int(book.progressFraction * 100))%")
                                    .font(.system(size: 12))
                                    .foregroundStyle(MoliTheme.inkSecondary)
                            }
                            Spacer()
                            Text("\(book.totalReadSeconds / 60) 分钟")
                                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                .foregroundStyle(MoliTheme.crimson)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(18)
                .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 20))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
    }
}
