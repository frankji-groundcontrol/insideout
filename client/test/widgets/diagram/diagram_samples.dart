/// One drawing of every supported kind, as models write them.
const diagramSamples = {
  'flowchart': '''
---
title: Sync
---
%%{init: {'theme': 'base'}}%%
flowchart TD
    A([老师打开笔记本，准备写今天的课堂观察记录，并且希望离线也能保存]) --> B{Online?}
    B -->|Yes| C[Sync to server]
    B -->|No| D["Save locally<br/>(offline queue)"]
    C --> E[(Notes DB)]
    D -.->|retry| B
    E ==> F((Done))
    D --> D
    E --> G{{Audit}} & H[/Export/] --> I[[Report]]
    A --> I
    %% colours
    classDef hot fill:#f96
    class A hot
    style B fill:#fff
''',
  'flowchart-groups': r'''
graph LR
  subgraph client [Client App]
    UI[Flutter UI] --> Store[(Local store)]
    UI --> Worker[Web Worker]
  end
  subgraph server ["Server (Go)"]
    direction TB
    API[API] --> Auth[Auth]
    API --> Agent[Coach agent]
    subgraph data [数据层]
      PG[(PostgreSQL)]
      Cache[(Cache)]
    end
    Agent --> PG
  end
  Worker -- stream --> API
  Store <-->|sync| API
  Agent --> LLM>Model provider]
  LLM -.-> Worker
''',
  'state': '''
stateDiagram-v2
    [*] --> Draft
    Draft --> Review : submit for review
    Review --> Draft : changes requested
    state "Ready to ship" as Ready
    Review --> Ready : approved
    note right of Review : two people
    state Ready {
      [*] --> Queued
      Queued --> Running
      Running --> [*]
    }
    Ready --> [*]
''',
  'sequence': '''
sequenceDiagram
    autonumber
    actor T as 老师
    participant App
    participant API as Go API
    participant DB as PostgreSQL
    T->>+App: 写一条笔记
    App->>App: Validate the text
    loop Every 5 seconds
        App->>API: POST /notes
        alt saved
            API->>DB: INSERT
            DB-->>API: ok
            API-->>App: 201 Created
        else offline
            API--xApp: network error
        end
    end
    Note over App,API: Retries keep the same idempotency key, so nothing is stored twice
    App-->>-T: Done
    Note right of DB: Row-level security
''',
  'pie': '''
pie showData title Devices in use
    "Phones" : 52
    "Laptops" : 28
    "Tablets" : 12
    "平板与其他设备" : 5
    "Desktops" : 3
''',
  'xychart': '''
xychart-beta
    title "Notes per month"
    x-axis [Jan, Feb, Mar, Apr, May, Jun]
    y-axis "Count" -10 --> 50
    bar [10, 25, 40, -6, 32, 18]
    line [12, 20, 34, 5, 30, 22]
''',
  'xychart-lines': '''
xychart-beta
    title "活跃用户"
    x-axis "Week" 1 --> 5
    y-axis "Users"
    line "Teachers" [1200, 1900, 3000, 4100, 5200]
    line "Students" [2000, 2400, 2900, 4300, 5100]
    line "Parents" [300, 500, 900, 1200, 1500]
''',
  'gantt': '''
gantt
    title Pilot plan
    dateFormat YYYY-MM-DD
    excludes weekends
    section 准备
    Interviews with teachers :done, a1, 2026-01-05, 7d
    写需求文档 :active, a2, after a1, 5d
    section Build
    Offline store :crit, b1, after a2, 10d
    Sync engine :b2, after a2, 2w
    Launch :milestone, m1, after b1 b2, 0d
''',
  'timeline': '''
timeline
    title History of the project
    section First year
        2024 : Idea : First interviews with teachers
        2025 : Prototype
             : Pilot in three schools
    section 第二年
        2026 : 正式发布，面向所有学校开放注册
''',
  'mindmap': '''
mindmap
  root((PRD))
    Goals
      Offline first
      减少老师的重复劳动
    Risks
      Privacy
        Student names
      Cost
    Users::icon(fa fa-user)
    ["Open<br/>questions"]
''',
  'quadrant': '''
quadrantChart
    title Reach and effort
    x-axis Low Effort --> High Effort
    y-axis Low Reach --> High Reach
    quadrant-1 Plan
    quadrant-2 Do now
    quadrant-3 Skip
    quadrant-4 Rethink
    Sync: [0.7, 0.8]
    离线笔记: [0.3, 0.75]
    Export: [0.32, 0.72]
    Themes: [0.2, 0.2]
''',
  'er': '''
erDiagram
    TEACHER ||--o{ NOTE : writes
    NOTE }|--|| CLASSROOM : "belongs to"
    NOTE ||--o| ATTACHMENT : has
    TEACHER {
        uuid id PK "主键"
        string email UK
        string name
    }
    NOTE {
        uuid id PK
        uuid teacher_id FK
        text body "markdown"
    }
''',
  'class': '''
classDiagram
    class Note {
      <<abstract>>
      +String text
      +DateTime createdAt
      +save() bool
    }
    class Lesson["课堂 Lesson"] {
      +List~String~ goals
    }
    Note <|-- Lesson
    Note <|-- Journal
    Lesson "1" *-- "many" Step : contains
    Journal ..> Exporter : uses
    Journal : +export(Format f)
    Step o-- Media
''',
};
