import router from '@ohos.router';
import http from '@ohos.net.http';

// ==========================================
// 数据结构声明区
// ==========================================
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

interface AiMessage {
  role: string;
  content: string;
}

interface AiRequestPayload {
  model: string;
  messages: AiMessage[];
}

interface AiResponseMessage {
  content: string;
}

interface AiChoice {
  message: AiResponseMessage;
}

interface AiResponsePayload {
  choices: AiChoice[];
}

@Entry
@Component
struct HealthHistoryPage {
  @State recordList: HealthRecord[] = [];
  @State stats: HealthStats = { avgSteps: 0, feverWarnings: 0, trendWarnings: 0, predWarnings: 0, topSuggestion: "" };
  @State avgScore: number = 0;
  @State isLoading: boolean = true;

  @State aiSuggestion: string = "✨ 正在召唤 AI 专家进行全面诊断...";
  private aiTimer: number = -1;

  dialogController: CustomDialogController = new CustomDialogController({
    builder: FormulaDetailDialog(),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  })

  aboutToAppear() {
    this.loadHistoryData();
  }

  aboutToDisappear() {
    clearInterval(this.aiTimer);
  }

  async loadHistoryData() {
    this.isLoading = true;
    let httpRequest = http.createHttp();
    let currentDeviceId = AppStorage.get<string>('currentDeviceId') || '';
    try {
      let response = await httpRequest.request(
        ``,
        { method: http.RequestMethod.GET, header: { 'Content-Type': 'application/json' } }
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

        this.generateHistoryAI();
      }
    } catch (e) {
      console.error("Fetch Error: " + (e as Error).message);
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  async generateHistoryAI() {
    clearInterval(this.aiTimer);
    this.aiSuggestion = "✨ 正在深度分析近30日数据...";
    let prompt = `作为宠物健康专家，请根据以下近30日数据提供200字的综合诊断建议(不要加星号等Markdown格式，直接输出纯文本)：综合得分${this.avgScore}，平均步数${this.stats.avgSteps}，发热预警${this.stats.feverWarnings}次，活跃降低预警${this.stats.trendWarnings}次。`;

    let reqPayload: AiRequestPayload = {
      model: "ep-m-20260516220120-4h45g",
      messages: [{ role: "user", content: prompt }]
    };

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(
        "https://ark.cn-beijing.volces.com/api/v3/chat/completions",
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ark-0aa7e876-fb64-45e0-8d2f-b00b91bb1d0f-adc85'
          },
          extraData: JSON.stringify(reqPayload),
          readTimeout: 20000,
          connectTimeout: 20000
        }
      );

      if (response.responseCode === 200) {
        let resObj = JSON.parse(response.result.toString()) as AiResponsePayload;
        let fullText = resObj.choices[0].message.content;

        this.aiSuggestion = "";
        let currentIndex = 0;
        this.aiTimer = setInterval(() => {
          if (currentIndex < fullText.length) {
            this.aiSuggestion = fullText.substring(0, currentIndex + 1);
            currentIndex += 1;
          } else {
            clearInterval(this.aiTimer);
          }
        }, 40);
      } else {
        this.aiSuggestion = "AI分析生成失败，请点击重试。";
      }
    } catch (e) {
      this.aiSuggestion = "网络异常，无法连接AI服务器，请重试。";
    } finally {
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')

      Column() {
        Row() {
          Image($r('app.media.previous'))
            .width(24).height(24).fillColor('#202124')
            .onClick(() => router.back())
          Text("健康档案及分析").fontSize(22).fontWeight(600).fontColor('#202124').margin({ left: 16 })
          Blank()
        }
        .width('100%').padding({ left: 24, right: 24, top: 45, bottom: 15 })

        // 🌟 核心修复：移除 Scroll，直接使用 List 作为唯一的滚动容器！
        List({ space: 0 }) {

          // 第一个模块：顶部的 AI 分析大盘全部塞入第一个 ListItem
          ListItem() {
            Column() {
              if (!this.isLoading) {
                this.AnalysisDashboard()
              } else {
                LoadingProgress().width(40).height(40).color('#1A73E8').margin({ top: 80, bottom: 80 })
              }

              Row() {
                Text("历史记录明细").fontSize(18).fontWeight(600).fontColor('#202124')
                Blank()
                Text(`共 ${this.recordList.length} 条`).fontSize(13).fontWeight(500).fontColor('#5F6368')
                  .backgroundColor('#F1F3F4').padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
              }
              .width('100%').padding({ left: 24, right: 24, top: 25, bottom: 12 })
            }
          }

          // 第二个模块：历史记录的真实项
          ForEach(this.recordList, (item: HealthRecord) => {
            ListItem() {
              this.HistoryCard(item)
            }
            .padding({ left: 20, right: 20, bottom: 12 }) // 间距通过 padding 优雅实现
            .onClick(() => {
              router.pushUrl({ url: 'pages/HealthDetailPage', params: { date: item.date } })
            })
          })

          // 底部留白
          ListItem() {
            Row().height(40).width('100%')
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring) // 保留丝滑的回弹效果
      }
    }.width('100%').height('100%')
  }

  @Builder
  AnalysisDashboard() {
    Column() {
      Column() {
        Row() {
          Column() {
            Text("近30日综合指数").fontSize(13).fontWeight(600).fontColor('#5F6368').margin({ bottom: 4 })
            Text(this.avgScore.toString()).fontSize(56).fontWeight(700).fontColor('#1A73E8')
          }.alignItems(HorizontalAlign.Start)

          Blank()
          Button({ type: ButtonType.Circle }) {
            Text("i").fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1A73E8').fontStyle(FontStyle.Italic)
          }.width(44).height(44).backgroundColor('#E8F0FE').onClick(() => { this.dialogController.open() })
        }.width('100%').alignItems(VerticalAlign.Top).margin({ bottom: 20 })

        Column({ space: 8 }) {
          this.RuleTag("#1A73E8", "#E8F0FE", "健康指数", "基于体温/步数/风险的加权")
          this.RuleTag("#EA4335", "#FCE8E6", "异常发热", "日内累计 2h > 39.1℃")
          this.RuleTag("#F29900", "#FEF7E0", "趋势预警", "连续2日活跃度下降 >30%")
          this.RuleTag("#9334E6", "#F3E8FD", "风险预测", "3日体温/步数斜率监测")
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      .width('92%').padding(24).backgroundColor('#FFFFFF').borderRadius(28)
      .border({ width: 1, color: '#F1F3F4' }).shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })
      .margin({ top: 10, bottom: 15 })

      Grid() {
        GridItem() { this.StatCell("平均步数", this.stats.avgSteps.toString(), "步/日", "#1A73E8") }
        GridItem() { this.StatCell("异常发热", this.stats.feverWarnings.toString(), "天", "#EA4335") }
        GridItem() { this.StatCell("趋势预警", this.stats.trendWarnings.toString(), "次", "#F29900") }
        GridItem() { this.StatCell("风险预测", this.stats.predWarnings.toString(), "次", "#9334E6") }
      }.columnsTemplate('1fr 1fr').rowsTemplate('1fr 1fr').columnsGap(12).rowsGap(12).width('92%').height(200)

      Column({ space: 8 }) {
        Row() {
          Text("").fontSize(16).margin({ right: 8 })
          Text("AI 综合诊断建议")
            .fontSize(15).fontWeight(600).fontColor('#202124')
          Blank()
          Button("↺ 重试")
            .fontSize(13).fontWeight(600).fontColor('#1A73E8').backgroundColor('transparent').padding(4)
            .onClick(() => this.generateHistoryAI())
        }.width('100%')

        // 🌟 修复：去掉 .animation，防止与极高频的文本长度改变打架
        Text(this.aiSuggestion)
          .fontSize(14).fontWeight(500).fontColor('#5F6368')
          .lineHeight(24)
          .margin({ top: 6 })
      }
      .width('92%').padding(20).backgroundColor('#F8F9FA')
      .borderRadius(24).border({ width: 1, color: '#E8EAED' })
      .alignItems(HorizontalAlign.Start).margin({ top: 15 })
    }
  }

  @Builder RuleTag(textColor: string, bgColor: string, label: string, desc: string) {
    Row() {
      Text(label).fontSize(11).fontWeight(600).fontColor(textColor).backgroundColor(bgColor)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(8).margin({ right: 10 })
      Text(desc).fontSize(12).fontColor('#5F6368').maxLines(1).layoutWeight(1)
    }.width('100%')
  }

  @Builder StatCell(title: string, value: string, unit: string, color: string) {
    Column() {
      Text(title).fontSize(13).fontWeight(500).fontColor('#5F6368').margin({ bottom: 8 })
      Row() {
        Text(value).fontSize(28).fontWeight(700).fontColor(color)
        Text(unit).fontSize(12).fontWeight(600).fontColor('#9AA0A6').margin({ left: 4, bottom: 4 })
      }.alignItems(VerticalAlign.Bottom)
    }.width('100%').height('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(24)
    .border({ width: 1, color: '#F1F3F4' }).alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Center)
  }

  getCardStyle(warningType: string): CardStyle {
    if (warningType === 'fever') return { statusColor: '#EA4335', cardBorderColor: '#FCE8E6', bgColor: '#FFFCFC' };
    if (warningType === 'trend') return { statusColor: '#F29900', cardBorderColor: '#FEF7E0', bgColor: '#FFFEFA' };
    if (warningType !== 'none') return { statusColor: '#9334E6', cardBorderColor: '#F3E8FD', bgColor: '#FDFBFF' };
    return { statusColor: '#1E8E3E', cardBorderColor: '#F1F3F4', bgColor: '#FFFFFF' };
  }

  @Builder HistoryCard(item: HealthRecord) {
    Row() {
      Column({ space: 6 }) {
        Text(item.date).fontSize(13).fontWeight(600).fontColor('#9AA0A6')
        Text(item.status).fontSize(16).fontWeight(700).fontColor(this.getCardStyle(item.warningType).statusColor)
        if (item.warningMsg) Text(item.warningMsg).fontSize(12).fontColor('#5F6368').maxLines(1)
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
    .width('100%').padding(20).backgroundColor(this.getCardStyle(item.warningType).bgColor)
    .borderRadius(24).border({ width: 1, color: this.getCardStyle(item.warningType).cardBorderColor })
    .shadow({ radius: 10, color: 'rgba(0,0,0,0.02)', offsetY: 4 })
  }
}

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
      Button("知道了").onClick(() => this.controller.close()).margin({ top: 24 })
        .width('100%').height(48).backgroundColor('#F1F3F4').fontColor('#1A73E8').fontSize(16).fontWeight(600)
    }.width('90%').padding(24).backgroundColor('#FFFFFF').borderRadius(28)
  }
  @Builder FormulaItem(title: string, content: string) {
    Column({ space: 6 }) {
      Text(title).fontSize(15).fontWeight(700).fontColor('#202124')
      Text(content).fontSize(13).fontWeight(500).fontColor('#5F6368').lineHeight(22)
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}