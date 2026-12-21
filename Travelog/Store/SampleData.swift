import Foundation

// MARK: - Sample content

private func sampleMoment(_ day: LocalDate, _ hour: Int, _ minute: Int = 0, in zone: TimeZone) -> Date {
    day.date(in: zone, hour: hour, minute: minute) ?? Date()
}

extension AppStore {
    /// Adds a small, date-relative sample set without removing anything that is
    /// already on this phone. Dates are generated from today so the three trips
    /// demonstrate ongoing, upcoming and ended states at any time.
    @discardableResult
    func loadSampleData() -> Bool {
        guard !isReadOnly else { return false }
        return performBatch {
        let currentZone = TimeZone.current
        let today = LocalDate(Date(), in: currentZone)

        // 1 — An ongoing trip in Tokyo

        let tokyoZone = TimeZone(identifier: "Asia/Tokyo") ?? currentZone
        let tokyoStart = today.adding(days: -1)
        let tokyoEnd = today.adding(days: 4)
        let tokyoID = addTrip(Trip(
            title: "东京 · 街角与电车",
            destinationName: "东京",
            startLocalDate: tokyoStart,
            endLocalDate: tokyoEnd,
            timeZoneID: "Asia/Tokyo",
            companions: "和小满",
            summary: "不赶景点的一周。早起去市场，下午随便坐一趟电车，晚上找一家小店慢慢吃。",
            colorToken: "ocean",
            placeLocation: PlaceLocation(
                name: "东京",
                address: "日本东京都",
                latitude: 35.6762,
                longitude: 139.6503
            )
        ))

        let tokyoDayTwo = tokyoStart.adding(days: 1)
        let tokyoDayThree = tokyoStart.adding(days: 2)

        addEntry(JournalEntry(
            tripID: tokyoID,
            title: "落地后的第一碗拉面",
            bodyMarkdown: "飞机比预想中早到了半小时。把行李寄存在酒店，拐进旁边的小巷，找到一家只有八个座位的拉面店。\n\n汤很浓，叉烧入口就化。老板娘问我们从哪里来，听到“上海”之后笑着说了句“欢迎”。\n\n**旅行真正开始的瞬间，大概就是第一口热汤。**",
            occurredAt: sampleMoment(tokyoDayTwo, 12, 40, in: tokyoZone),
            timeZoneID: "Asia/Tokyo",
            locationName: "新宿 · 思い出横丁",
            placeLocation: PlaceLocation(
                name: "新宿思い出横丁",
                address: "日本东京都新宿区西新宿 1 丁目",
                latitude: 35.6938,
                longitude: 139.6995
            ),
            mood: .happy,
            tags: ["美食", "初到"],
            isFavorite: true
        ))

        addEntry(JournalEntry(
            tripID: tokyoID,
            title: "涩谷的雨夜",
            bodyMarkdown: "傍晚开始下雨，没带伞，索性站在路口看人潮。绿灯一亮，几百个人同时朝不同方向走，又在下一次红灯前安静下来。\n\n回酒店的电车上，小满靠着车窗睡着了。",
            occurredAt: sampleMoment(tokyoDayTwo, 19, 20, in: tokyoZone),
            timeZoneID: "Asia/Tokyo",
            locationName: "涩谷十字路口",
            placeLocation: PlaceLocation(
                name: "涩谷十字路口",
                address: "日本东京都涩谷区道玄坂 2 丁目",
                latitude: 35.6595,
                longitude: 139.7005
            ),
            mood: .calm,
            tags: ["雨天", "城市漫步"]
        ))

        addItinerary(ItineraryItem(
            tripID: tokyoID,
            localDay: tokyoStart,
            title: "酒店寄存行李",
            kind: .stay,
            startAt: sampleMoment(tokyoStart, 9, 0, in: tokyoZone),
            endAt: sampleMoment(tokyoStart, 9, 30, in: tokyoZone),
            timeZoneID: "Asia/Tokyo",
            locationName: "新宿格拉斯丽酒店",
            placeLocation: PlaceLocation(
                name: "新宿格拉斯丽酒店",
                address: "日本东京都新宿区歌舞伎町 1-19-1",
                latitude: 35.6955,
                longitude: 139.7002
            ),
            notes: "前台在 8 楼，入住时间是 15:00。"
        ))
        addItinerary(ItineraryItem(
            tripID: tokyoID,
            localDay: tokyoStart,
            title: "明治神宫散步",
            kind: .activity,
            startAt: sampleMoment(tokyoStart, 15, 0, in: tokyoZone),
            endAt: sampleMoment(tokyoStart, 17, 30, in: tokyoZone),
            timeZoneID: "Asia/Tokyo",
            locationName: "明治神宫",
            placeLocation: PlaceLocation(
                name: "明治神宫",
                address: "日本东京都涩谷区代代木神园町 1-1",
                latitude: 35.6764,
                longitude: 139.6993
            ),
            notes: "从原宿站步行约 5 分钟。"
        ))
        addItinerary(ItineraryItem(
            tripID: tokyoID,
            localDay: tokyoDayTwo,
            title: "涩谷十字路口看夜景",
            kind: .activity,
            startAt: sampleMoment(tokyoDayTwo, 19, 0, in: tokyoZone),
            timeZoneID: "Asia/Tokyo",
            locationName: "涩谷 SKY",
            placeLocation: PlaceLocation(
                name: "涩谷 SKY",
                address: "日本东京都涩谷区涩谷 2-24-12",
                latitude: 35.6580,
                longitude: 139.7016
            ),
            notes: "日落前 30 分钟上观景台。"
        ))
        addItinerary(ItineraryItem(
            tripID: tokyoID,
            localDay: tokyoDayThree,
            title: "自由安排 · 去下北泽淘唱片",
            kind: .note,
            isAllDay: true,
            timeZoneID: "Asia/Tokyo",
            locationName: "下北泽",
            placeLocation: PlaceLocation(
                name: "下北泽",
                address: "日本东京都世田谷区北泽 2 丁目",
                latitude: 35.6614,
                longitude: 139.6683
            ),
            notes: "不设闹钟，睡到自然醒。"
        ))

        addReservation(Reservation(
            tripID: tokyoID,
            kind: .hotel,
            title: "新宿格拉斯丽酒店",
            provider: "Hotel Gracery Shinjuku",
            confirmationNumber: "TYO-2026-8842",
            startAt: sampleMoment(tokyoStart, 15, 0, in: tokyoZone),
            startTimeZoneID: "Asia/Tokyo",
            endAt: sampleMoment(tokyoEnd, 11, 0, in: tokyoZone),
            endTimeZoneID: "Asia/Tokyo",
            locationName: "东京都新宿区歌舞伎町 1-19-1",
            placeLocation: PlaceLocation(
                name: "新宿格拉斯丽酒店",
                address: "日本东京都新宿区歌舞伎町 1-19-1",
                latitude: 35.6955,
                longitude: 139.7002
            ),
            notes: "已含早餐。入住时出示护照。"
        ))

        addMemo(Memo(
            tripID: tokyoID,
            kind: .checklist,
            title: "东京随身清单",
            isPinned: true,
            items: [
                ChecklistItem(text: "护照和签证页复印件", isDone: true, completedAt: Date()),
                ChecklistItem(text: "开通 eSIM", isDone: true, completedAt: Date()),
                ChecklistItem(text: "充电宝和转换插头", isDone: true, completedAt: Date()),
                ChecklistItem(text: "折叠伞"),
                ChecklistItem(text: "给同事带的小点心")
            ]
        ))

        // 2 — An upcoming trip to Dali

        let chinaZone = TimeZone(identifier: "Asia/Shanghai") ?? currentZone
        let daliStart = today.adding(days: 18)
        let daliEnd = today.adding(days: 23)
        let daliID = addTrip(Trip(
            title: "大理 · 去有风的地方",
            destinationName: "大理",
            startLocalDate: daliStart,
            endLocalDate: daliEnd,
            timeZoneID: "Asia/Shanghai",
            companions: "和家人",
            summary: "环一次洱海，在古城住两晚。行程留白，不把假期排满。",
            colorToken: "forest",
            placeLocation: PlaceLocation(
                name: "大理",
                address: "中国云南省大理白族自治州",
                latitude: 25.6065,
                longitude: 100.2676
            )
        ))

        addItinerary(ItineraryItem(
            tripID: daliID,
            localDay: daliStart,
            title: "抵达大理 · 前往古城",
            kind: .transport,
            startAt: sampleMoment(daliStart, 10, 30, in: chinaZone),
            endAt: sampleMoment(daliStart, 12, 0, in: chinaZone),
            timeZoneID: "Asia/Shanghai",
            locationName: "大理凤仪机场",
            placeLocation: PlaceLocation(
                name: "大理凤仪机场",
                address: "中国云南省大理白族自治州大理市机场路",
                latitude: 25.6494,
                longitude: 100.3196
            ),
            notes: "提前一天约好接机。"
        ))
        addItinerary(ItineraryItem(
            tripID: daliID,
            localDay: daliStart,
            title: "大理古城慢慢逛",
            kind: .activity,
            startAt: sampleMoment(daliStart, 15, 0, in: chinaZone),
            timeZoneID: "Asia/Shanghai",
            locationName: "大理古城",
            placeLocation: PlaceLocation(
                name: "大理古城",
                address: "中国云南省大理白族自治州大理市大理镇",
                latitude: 25.6929,
                longitude: 100.1610
            ),
            notes: "人民路、五华楼，晚上吃烤乳扇。"
        ))
        addItinerary(ItineraryItem(
            tripID: daliID,
            localDay: daliStart.adding(days: 1),
            title: "环洱海西线骑行",
            kind: .activity,
            startAt: sampleMoment(daliStart.adding(days: 1), 9, 0, in: chinaZone),
            endAt: sampleMoment(daliStart.adding(days: 1), 17, 0, in: chinaZone),
            timeZoneID: "Asia/Shanghai",
            locationName: "龙龛码头 → 喜洲",
            placeLocation: PlaceLocation(
                name: "龙龛码头",
                address: "中国云南省大理白族自治州大理市龙龛村",
                latitude: 25.7040,
                longitude: 100.1940
            ),
            notes: "防晒、帽子和足够的水。"
        ))

        addReservation(Reservation(
            tripID: daliID,
            kind: .flight,
            title: "上海 → 大理",
            provider: "东方航空",
            confirmationNumber: "MU9728-K7Q2P9",
            startAt: sampleMoment(daliStart, 8, 20, in: chinaZone),
            startTimeZoneID: "Asia/Shanghai",
            endAt: sampleMoment(daliStart, 12, 0, in: chinaZone),
            endTimeZoneID: "Asia/Shanghai",
            locationName: "大理凤仪机场",
            placeLocation: PlaceLocation(
                name: "大理凤仪机场",
                address: "中国云南省大理白族自治州大理市机场路",
                latitude: 25.6494,
                longitude: 100.3196
            ),
            notes: "提前 2 小时到机场，行李额 20kg。"
        ))

        addMemo(Memo(
            tripID: daliID,
            kind: .checklist,
            title: "出发前要确认",
            items: [
                ChecklistItem(text: "确认接机司机电话"),
                ChecklistItem(text: "下载云南离线地图", isDone: true, completedAt: Date()),
                ChecklistItem(text: "带防晒霜和墨镜"),
                ChecklistItem(text: "给相机充好电")
            ]
        ))

        // 3 — A finished trip to Lisbon

        let lisbonZone = TimeZone(identifier: "Europe/Lisbon") ?? currentZone
        let lisbonStart = today.adding(days: -46)
        let lisbonEnd = today.adding(days: -41)
        let lisbonID = addTrip(Trip(
            title: "里斯本 · 七丘与海",
            destinationName: "里斯本",
            startLocalDate: lisbonStart,
            endLocalDate: lisbonEnd,
            timeZoneID: "Europe/Lisbon",
            companions: "一个人",
            summary: "第一次一个人去欧洲。迷路了很多次，也喝到了最好喝的咖啡。",
            colorToken: "sunset",
            placeLocation: PlaceLocation(
                name: "里斯本",
                address: "葡萄牙里斯本",
                latitude: 38.7223,
                longitude: -9.1393
            )
        ))

        addEntry(JournalEntry(
            tripID: lisbonID,
            title: "28 路电车上的黄昏",
            bodyMarkdown: "黄色的老电车吱呀吱呀地爬上坡，窗外的房子一栋比一栋颜色鲜亮。坐在我旁边的奶奶指了指窗外，说那是她每天都会经过的教堂。\n\n到了山顶，整座城市被落日染成橘色，特茹河在远处安静地发亮。\n\n> 有些地方，只去一次也足够记很久。",
            occurredAt: sampleMoment(lisbonStart.adding(days: 2), 18, 10, in: lisbonZone),
            timeZoneID: "Europe/Lisbon",
            locationName: "28 路电车 · 格拉萨",
            placeLocation: PlaceLocation(
                name: "格拉萨观景台",
                address: "Largo da Graça, 1170-165 Lisboa, Portugal",
                latitude: 38.7186,
                longitude: -9.1315
            ),
            mood: .grateful,
            tags: ["日落", "电车"],
            isFavorite: true
        ))
        addEntry(JournalEntry(
            tripID: lisbonID,
            title: "贝伦的蛋挞",
            bodyMarkdown: "排了二十分钟的队，拿到还烫手的蛋挞。撒上一点肉桂粉，站在店门口就吃完了。\n\n后来又回去买了第二个。",
            occurredAt: sampleMoment(lisbonStart.adding(days: 3), 10, 30, in: lisbonZone),
            timeZoneID: "Europe/Lisbon",
            locationName: "贝伦蛋挞店",
            placeLocation: PlaceLocation(
                name: "贝伦蛋挞店",
                address: "R. de Belém 84-92, 1300-085 Lisboa, Portugal",
                latitude: 38.6975,
                longitude: -9.2032
            ),
            mood: .happy,
            tags: ["美食", "一个人旅行"]
        ))

        addItinerary(ItineraryItem(
            tripID: lisbonID,
            localDay: lisbonStart.adding(days: 1),
            title: "乘 28 路电车到山顶",
            kind: .transport,
            startAt: sampleMoment(lisbonStart.adding(days: 1), 17, 30, in: lisbonZone),
            timeZoneID: "Europe/Lisbon",
            locationName: "Martim Moniz 站",
            placeLocation: PlaceLocation(
                name: "Martim Moniz 站",
                address: "Praça Martim Moniz, 1100-341 Lisboa, Portugal",
                latitude: 38.7161,
                longitude: -9.1359
            ),
            notes: "买一张 24 小时交通卡更划算。"
        ))
        addReservation(Reservation(
            tripID: lisbonID,
            kind: .hotel,
            title: "格拉萨的一间小公寓",
            provider: "Casa do Bairro",
            confirmationNumber: "LIS-5517-2049",
            startAt: sampleMoment(lisbonStart, 15, 0, in: lisbonZone),
            startTimeZoneID: "Europe/Lisbon",
            endAt: sampleMoment(lisbonEnd, 11, 0, in: lisbonZone),
            endTimeZoneID: "Europe/Lisbon",
            locationName: "里斯本 · 格拉萨",
            placeLocation: PlaceLocation(
                name: "格拉萨",
                address: "Graça, 1170 Lisboa, Portugal",
                latitude: 38.7187,
                longitude: -9.1320
            ),
            notes: "钥匙在门口的信箱里，密码已记在手机备忘录。",
            status: .cancelled
        ))
        addMemo(Memo(
            tripID: lisbonID,
            kind: .note,
            title: "下次还想再去",
            bodyMarkdown: "辛特拉留了两天没去，贝伦塔也只是路过。\n\n下次想坐火车去波尔图，沿着杜罗河一直走到日落。",
            items: []
        ))

        // 4 — Unassigned inbox material

        addEntry(JournalEntry(
            title: "下次想去：濑户内海",
            bodyMarkdown: "在杂志上看到直岛的南瓜和地中美术馆，记下来。\n\n也许可以凑一个三天的假期，坐渡轮在几个小岛之间慢慢走。",
            occurredAt: Date(),
            timeZoneID: currentZone.identifier,
            locationName: "灵感",
            mood: .calm,
            tags: ["灵感", "海岛"]
        ))

        addMemo(Memo(
            kind: .checklist,
            title: "通用行李清单",
            items: [
                ChecklistItem(text: "身份证 / 护照"),
                ChecklistItem(text: "充电器数据线", isDone: true, completedAt: Date()),
                ChecklistItem(text: "常用药"),
                ChecklistItem(text: "晴雨两用伞")
            ]
        ))
        }
    }
}
