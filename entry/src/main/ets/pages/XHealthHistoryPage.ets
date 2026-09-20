import router from '@ohos.router';
import http from '@ohos.net.http';

interface HealthRecord {
  date: string;
  temp: number;
  stepCount: number;
  status: string;
  score: number;
  feverHours: number;
  warningType: string;
  warningMsg: string;
}

interface HealthStats {
  avgSteps: number;
  feverWarnings: number;
  trendWarnings: number;
  predWarnings: number;
  topSuggestion: string;
}
interface CardStyle {
  statusColor: string;
  cardBorderColor: string;
  bgColor: string;
}
interface HealthApiResponse {
  stats: HealthStats;
  list: HealthRecord[];
}

@Entry
@Component
struct HealthHistoryPage {
  @State recordList: HealthRecord[] = [];
  @State stats: HealthStats = { avgSteps: 0, feverWarnings: 0, trendWarnings: 0, predWarnings: 0, topSuggestion: "正在分析健康数据..." };
  @State avgScore: number = 0;
  @State isLoading: boolean = true;

  dialogController: CustomDialogController = new CustomDialogController({
    builder: FormulaDetailDialog(),
    autoCancel: true,
    alignment: DialogAlignment.Center, // 居中更符合现代弹窗规范
    customStyle: true
  })

  aboutToAppear() {
    this.loadHistoryData();
  }

  async loadHistoryData() {
    let httpRequest = http.createHttp();
    // 👇 获取当前全局选中的设备ID
    let currentDeviceId = AppStorage.get<string>('currentDeviceId') || '';
    try {
      let response = await httpRequest.request(
        // 👇 在 URL 后面动态拼接 device_id
        ``,
        { method: http.RequestMethod.GET,
          header: {
            'Content-Type': 'application/json',
            'Host': ''
          }}
      );
      if (response.responseCode === http.ResponseCode.OK) {
        const resultData = JSON.parse(response.result.toString()) as HealthApiResponse;
        this.stats = resultData.stats;
        this.recordList = resultData.list;

        if (this.recordList.length > 0) {
          let sum = 0;
          this.recordList.forEach(r => sum += r.score);
          this.avgScore = Math.floor(sum / this.recordList.length);
        }
      }
    } catch (e) {
      console.error("Fetch Error: " + (e as Error).message);
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 谷歌风经典的极浅灰背景
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')

      Column() {
        // --- 顶部导航栏 ---
        Row() {
          Image($r('app.media.previous'))
            .width(24).height(24).fillColor('#202124')
            .onClick(() => router.back())
          Text("健康档案及分析").fontSize(22).fontWeight(600).fontColor('#202124').margin({ left: 16 })
          Blank()
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 45, bottom: 15 })

        Scroll() {
          Column() {
            if (!this.isLoading) {
              this.AnalysisDashboard()
            } else {
              LoadingProgress().width(40).height(40).color('#1A73E8').margin({ top: 80, bottom: 80 })
            }

            // --- 历史明细 Header ---
            Row() {
              Text("历史记录明细").fontSize(18).fontWeight(600).fontColor('#202124')
              Blank()
              Text(`共 ${this.recordList.length} 条`).fontSize(13).fontWeight(500).fontColor('#5F6368')
                .backgroundColor('#F1F3F4').padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
            }
            .width('100%')
            .padding({ left: 24, right: 24, top: 25, bottom: 12 })

            // --- 历史明细 列表 ---
            List({ space: 12 }) {
              ForEach(this.recordList, (item: HealthRecord) => {
                ListItem() {
                  this.HistoryCard(item)
                }
                .onClick(() => {
                  router.pushUrl({
                    url: 'pages/HealthDetailPage',
                    params: { date: item.date }
                  })
                })
              })
            }
            .width('100%')
            .edgeEffect(EdgeEffect.Spring)
            .padding({ left: 20, right: 20, bottom: 40 })
          }
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  // ==========================================
  // UI Builder 构建函数区 (高级谷歌风重构)
  // ==========================================

  @Builder
  AnalysisDashboard() {
    Column() {
      // 1. 核心大盘卡片 (整合了分数与标签)
      Column() {
        Row() {
          Column() {
            Text("近30日综合指数").fontSize(13).fontWeight(600).fontColor('#5F6368').margin({ bottom: 4 })
            Text(this.avgScore.toString()).fontSize(56).fontWeight(700).fontColor('#1A73E8') // Google Blue
          }.alignItems(HorizontalAlign.Start)

          Blank()

          // 优雅的说明按钮
          Button({ type: ButtonType.Circle }) {
            Text("i").fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A73E8').fontStyle(FontStyle.Italic)
          }
          .width(44).height(44).backgroundColor('#E8F0FE')
          .onClick(() => { this.dialogController.open() })
        }
        .width('100%').alignItems(VerticalAlign.Top).margin({ bottom: 20 })

        // 诊断维度标签组 (Tonal Palette 柔和色系)
        Column({ space: 8 }) {
          this.RuleTag("#1A73E8", "#E8F0FE", "健康指数", "基于体温/步数/风险的加权") // Blue
          this.RuleTag("#EA4335", "#FCE8E6", "异常发热", "日内累计 2h > 39.1℃")       // Red
          this.RuleTag("#F29900", "#FEF7E0", "趋势预警", "连续2日活跃度下降 >30%")    // Yellow
          this.RuleTag("#9334E6", "#F3E8FD", "风险预测", "3日体温/步数斜率监测")       // Purple
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      .width('92%')
      .padding(24)
      .backgroundColor('#FFFFFF')
      .borderRadius(28)
      .border({ width: 1, color: '#F1F3F4' })
      .shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
      .margin({ top: 10, bottom: 15 })

      // 2. 统计四宫格 (纯净边框卡片)
      Grid() {
        GridItem() { this.StatCell("平均步数", this.stats.avgSteps.toString(), "步/日", "#1A73E8") }
        GridItem() { this.StatCell("异常发热", this.stats.feverWarnings.toString(), "天", "#EA4335") }
        GridItem() { this.StatCell("趋势预警", this.stats.trendWarnings.toString(), "次", "#F29900") }
        GridItem() { this.StatCell("风险预测", this.stats.predWarnings.toString(), "次", "#9334E6") }
      }
      .columnsTemplate('1fr 1fr')
      .rowsTemplate('1fr 1fr')
      .columnsGap(12).rowsGap(12)
      .width('92%').height(200)

      // 3. AI 智能诊断建议卡片
      Column({ space: 8 }) {
        Row() {
          // Google 经典的 Sparkle / Alert 图标占位
          Text("✨").fontSize(16).margin({ right: 8 })
          Text("综合诊断建议")
            .fontSize(15).fontWeight(600).fontColor('#202124')
        }

        Text(this.stats.topSuggestion)
          .fontSize(14).fontWeight(500).fontColor('#5F6368')
          .lineHeight(22)
          .margin({ top: 4 })
      }
      .width('92%')
      .padding(20)
      .backgroundColor('#F8F9FA') // 极浅灰底色
      .borderRadius(24)
      .border({ width: 1, color: '#E8EAED' })
      .alignItems(HorizontalAlign.Start)
      .margin({ top: 15 })
    }
  }

  // 柔和色系标签 (Material Tonal Chip)
  @Builder
  RuleTag(textColor: string, bgColor: string, label: string, desc: string) {
    Row() {
      Text(label)
        .fontSize(11).fontWeight(600).fontColor(textColor)
        .backgroundColor(bgColor)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .borderRadius(8)
        .margin({ right: 10 })
      Text(desc)
        .fontSize(12).fontColor('#5F6368').maxLines(1).layoutWeight(1)
    }.width('100%')
  }

  // 纯白宫格卡片
  @Builder
  StatCell(title: string, value: string, unit: string, color: string) {
    Column() {
      Text(title).fontSize(13).fontWeight(500).fontColor('#5F6368').margin({ bottom: 8 })
      Row() {
        Text(value).fontSize(28).fontWeight(700).fontColor(color)
        Text(unit).fontSize(12).fontWeight(600).fontColor('#9AA0A6').margin({ left: 4, bottom: 4 })
      }.alignItems(VerticalAlign.Bottom)
    }
    .width('100%').height('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .border({ width: 1, color: '#F1F3F4' })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
  }

  // 高级浮岛历史卡片
  // 🌟 修复 1：把逻辑抽离成普通辅助函数，避开 ArkTS 的 UI 语法限制
  getCardStyle(warningType: string): CardStyle {
    if (warningType === 'fever') {
      return { statusColor: '#EA4335', cardBorderColor: '#FCE8E6', bgColor: '#FFFCFC' };
    } else if (warningType === 'trend') {
      return { statusColor: '#F29900', cardBorderColor: '#FEF7E0', bgColor: '#FFFEFA' };
    } else if (warningType !== 'none') {
      return { statusColor: '#9334E6', cardBorderColor: '#F3E8FD', bgColor: '#FDFBFF' };
    } else {
      // 默认绿色 (none)
      return { statusColor: '#1E8E3E', cardBorderColor: '#F1F3F4', bgColor: '#FFFFFF' };
    }
  }

  // 🌟 修复 2：纯净的声明式 UI 构建器
  @Builder
  HistoryCard(item: HealthRecord) {
    Row() {
      Column({ space: 6 }) {
        Text(item.date).fontSize(13).fontWeight(600).fontColor('#9AA0A6')
        // 直接调用辅助函数获取颜色
        Text(item.status)
          .fontSize(16).fontWeight(700).fontColor(this.getCardStyle(item.warningType).statusColor)
        if (item.warningMsg) {
          Text(item.warningMsg).fontSize(12).fontColor('#5F6368').maxLines(1)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Row({ space: 16 }) {
        Column() {
          Text(`${item.temp.toFixed(1)}℃`).fontSize(18).fontWeight(700).fontColor(item.temp >= 38.8 ? '#EA4335' : '#202124')
          Text("体温").fontSize(11).fontWeight(500).fontColor('#9AA0A6').margin({ top: 2 })
        }.alignItems(HorizontalAlign.End)

        Column() {
          Text(item.stepCount.toString()).fontSize(18).fontWeight(700).fontColor('#1A73E8')
          Text("步数").fontSize(11).fontWeight(500).fontColor('#9AA0A6').margin({ top: 2 })
        }.alignItems(HorizontalAlign.End)

        Image($r('app.media.previous')).width(14).height(14).rotate({ angle: 180 }).fillColor('#DADCE0')
      }
    }
    .width('100%')
    .padding(20)
    // 直接调用辅助函数获取背景色和边框色
    .backgroundColor(this.getCardStyle(item.warningType).bgColor)
    .borderRadius(24)
    .border({ width: 1, color: this.getCardStyle(item.warningType).cardBorderColor })
    .shadow({ radius: 10, color: 'rgba(0,0,0,0.02)', offsetY: 4 })
  }
}

// ==========================================
// 核心算法说明 弹窗 (现代化重构)
// ==========================================
@CustomDialog
struct FormulaDetailDialog {
  controller: CustomDialogController

  build() {
    Column() {
      Text("核心算法说明").fontSize(20).fontWeight(700).fontColor('#202124').margin({ bottom: 20 })

      Scroll() {
        Column({ space: 20 }) {
          this.FormulaItem("🔵 综合指数", "计算步骤：\n1. 取30日得分;\n2. 按时间近远分配权重 (1.0, 0.9, 0.81...);\n3. 执行 [得分×权重] 的加权平均计算，使近期状态对总分影响更大。")
          this.FormulaItem("🟠 趋势预警", "计算步骤：\n1. 计算30日步数平均值(μ);\n2. 判断 [今日步数] 与 [昨日步数];\n3. 若两值均同时满足 [< μ × 70%]，则触发趋势预警。")
          this.FormulaItem("🟣 风险预测", "计算步骤：\n1. 取连续3日体温均值;\n2. 计算数值斜率;\n3. 若满足 [今日 > 昨日 > 前日] 的严格递增趋势，判定潜在疾病风险。")
          this.FormulaItem("🔴 异常发热", "计算步骤：\n1. 检索24条小时级体温记录;\n2. 筛选 [体温 > 39.1℃] 的小时点;\n3. 统计计次，若累计时长 ≥ 2小时则触发。")
        }.alignItems(HorizontalAlign.Start)
      }.height(380)

      Button("知道了")
        .onClick(() => this.controller.close())
        .margin({ top: 24 })
        .width('100%').height(48)
        .backgroundColor('#F1F3F4')
        .fontColor('#1A73E8').fontSize(16).fontWeight(600)
    }
    .width('90%')
    .padding(24)
    .backgroundColor('#FFFFFF')
    .borderRadius(28)
  }

  @Builder
  FormulaItem(title: string, content: string) {
    Column({ space: 6 }) {
      Text(title).fontSize(15).fontWeight(700).fontColor('#202124')
      Text(content).fontSize(13).fontWeight(500).fontColor('#5F6368').lineHeight(22)
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}