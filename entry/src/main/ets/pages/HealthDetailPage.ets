import router from '@ohos.router';
import http from '@ohos.net.http';

// ==========================================
// 数据结构声明区 (完美解决 ArkTS 严格模式报错)
// ==========================================
interface HourlyMetric {
  hour: number;
  temp: number;
  steps: number;
  activeRatio: number;
}

// 👇 新增：针对大模型 API 请求和响应的严格接口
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
// 👆 新增结束


@Entry
@Component
struct HealthDetailPage {
  private params = router.getParams() as Record<string, Object>;
  private date: string = this.params?.date as string || "";

  @State @Watch('onDataUpdate') hourlyData: HourlyMetric[] = [];
  @State isLoading: boolean = true;
  @State maxTempObj: HourlyMetric = { hour: 0, temp: 0, steps: 0, activeRatio: 0 };
  @State maxStepsObj: HourlyMetric = { hour: 0, temp: 0, steps: 0, activeRatio: 0 };
  @State peakActivityObj: HourlyMetric = { hour: 0, temp: 0, steps: 0, activeRatio: 0 };

  // 🌟 AI 分析专属状态
  @State aiDetailAnalysis: string = " 正在深度解析日内行为...";
  private aiTimer: number = -1;

  onDataUpdate() {}

  aboutToDisappear() {
    clearInterval(this.aiTimer);
  }

  async fetchDetailData() {
    let httpRequest = http.createHttp();
    let currentDeviceId = AppStorage.get<string>('currentDeviceId') || '';
    try {
      let url = ``;
      let response = await httpRequest.request(url);

      if (response.responseCode === 200) {
        let newData = JSON.parse(response.result.toString()) as HourlyMetric[];

        if (newData && newData.length > 0) {
          let tMax = newData[0]; let sMax = newData[0]; let aMax = newData[0];
          for (let i = 1; i < newData.length; i++) {
            let item = newData[i];
            if (Number(item.temp) > Number(tMax.temp)) tMax = item;
            if (Number(item.steps) > Number(sMax.steps)) sMax = item;
            if (Number(item.activeRatio) > Number(aMax.activeRatio)) aMax = item;
          }
          this.hourlyData = newData;
          this.maxTempObj = { hour: tMax.hour, temp: tMax.temp, steps: tMax.steps, activeRatio: tMax.activeRatio };
          this.maxStepsObj = { hour: sMax.hour, temp: sMax.temp, steps: sMax.steps, activeRatio: sMax.activeRatio };
          this.peakActivityObj = { hour: aMax.hour, temp: aMax.temp, steps: aMax.steps, activeRatio: aMax.activeRatio };

          // 加载完成后，立即触发 AI 行为解析
          this.generateDetailAI();
        }
      }
    } catch (e) {
      console.error("Detail Fetch Error: " + JSON.stringify(e));
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  // 🌟 AI 大模型请求与打字机特效 (修复了 ArkTS 严格模式报错)
  async generateDetailAI() {
    clearInterval(this.aiTimer);
    this.aiDetailAnalysis = "✨ 正在深度解析日内行为...";
    let prompt = `作为宠物健康专家，请根据以下今日数据提供200字的简要行为与健康分析(不要加星号等Markdown格式，直接输出纯文本)：最高体温${this.maxTempObj.temp}℃(在${this.maxTempObj.hour}点)，最高步数${this.maxStepsObj.steps}步(在${this.maxStepsObj.hour}点)，最高活跃率${this.peakActivityObj.activeRatio}%。`;

    // 💡 修复：利用明确声明的接口组装数据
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
          header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ark-0aa7e876-fb64-45e0-8d2f-b00b91bb1d0f-adc85' },
          extraData: JSON.stringify(reqPayload) // 👈 传入合法对象
        }
      );

      if (response.responseCode === 200) {
        // 💡 修复：将 JSON.parse 出来的 any 强转为明确声明的接口类型
        let resObj = JSON.parse(response.result.toString()) as AiResponsePayload;
        let fullText = resObj.choices[0].message.content;

        this.aiDetailAnalysis = "";
        let currentIndex = 0;
        this.aiTimer = setInterval(() => {
          if (currentIndex < fullText.length) {
            this.aiDetailAnalysis = fullText.substring(0, currentIndex + 1);
            currentIndex += 1;
          } else {
            clearInterval(this.aiTimer);
          }
        }, 40);
      } else {
        this.aiDetailAnalysis = "AI分析生成失败，请重试。";
      }
    } catch (e) {
      this.aiDetailAnalysis = "网络异常，无法连接AI服务器。";
    } finally {
      httpRequest.destroy();
    }
  }

  aboutToAppear() { this.fetchDetailData(); }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%').backgroundColor('#F7F9F8') // 统一谷歌灰底

      Scroll() {
        Column({ space: 20 }) {
          Row() {
            Image($r('app.media.previous')).width(24).height(24).fillColor('#202124').onClick(() => router.back())
            Text("日内行为记录").fontSize(22).fontWeight(600).fontColor('#202124').margin({ left: 16 })
          }.width('100%').padding({ left: 24, top: 45 })

          Column({ space: 15 }) {
            Row() {
              this.LegendItem("#1E8E3E", "体温")
              this.LegendItem("#1A73E8", "步数")
              this.LegendItem("#F29900", "活动率")
            }.width('100%').justifyContent(FlexAlign.Start)

            MultiLineChart({ data: this.hourlyData }).height(250).width('100%')

            Row() {
              Text("00:00").fontSize(11).fontColor('#9AA0A6')
              Blank()
              Text("12:00").fontSize(11).fontColor('#9AA0A6')
              Blank()
              Text("23:59").fontSize(11).fontColor('#9AA0A6')
            }.width('100%')
          }
          .width('92%').padding(20).backgroundColor('#FFF').borderRadius(28)
          .border({ width: 1, color: '#F1F3F4' }).shadow({ radius: 15, color: 'rgba(0,0,0,0.02)', offsetY: 5 })

          if (!this.isLoading) {
            StatDisplaySection({
              maxTempObj: this.maxTempObj,
              maxStepsObj: this.maxStepsObj,
              peakActivityObj: this.peakActivityObj
            }).width('92%')

            Column({ space: 8 }) {
              Row() {
                Text("✨").fontSize(16).margin({ right: 8 })
                Text("AI 深度行为解析").fontSize(15).fontWeight(600).fontColor('#202124')
                Blank()
                Button("↺ 重试").fontSize(13).fontWeight(600).fontColor('#1A73E8').backgroundColor('transparent')
                  .onClick(() => this.generateDetailAI()).padding(4)
              }.width('100%')

              Text(this.aiDetailAnalysis)
                .fontSize(14).fontWeight(500).fontColor('#5F6368')
                .lineHeight(24).margin({ top: 6 })
                .animation({ duration: 150, curve: Curve.EaseOut })
            }
            .width('92%').padding(20).backgroundColor('#E8F0FE')
            .borderRadius(24).border({ width: 1, color: '#D2E3FC' })
            .alignItems(HorizontalAlign.Start).margin({ top: 5, bottom: 5 })

            Column() {
              Row() {
                Text("算法规则简要分析").fontSize(18).fontWeight(700).fontColor('#202124').margin({ left: 4 })
                Blank()
                Text(this.date).fontSize(12).fontWeight(600).fontColor('#5F6368')
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 }).backgroundColor('#F1F3F4').borderRadius(12)
              }.width('100%').margin({ bottom: 15 })

              Column({ space: 16 }) {
                ForEach(this.getBehaviorAnalysisArray(), (item: string[]) => {
                  this.AnalysisModule(item[0], item[1])
                })
              }.width('100%')
            }
            .width('92%').padding(24).backgroundColor('#FFFFFF')
            .borderRadius(28).border({ width: 1, color: '#F1F3F4' }).margin({ top: 5 })
          }

        }.width('100%').padding({ bottom: 40 })
      }
      .scrollBar(BarState.Off)
    }
  }

  getBehaviorAnalysisArray(): string[][] {
    let fullText = this.getBehaviorAnalysis();
    let sections = fullText.split('\n\n');
    return sections.map(s => {
      let parts = s.split('】\n');
      if (parts.length > 1) return [parts[0].replace('【', ''), parts[1]];
      return ["综合概览", s];
    });
  }

  @Builder AnalysisModule(title: string, content: string) {
    Column({ space: 8 }) {
      Row() {
        Rect({ width: 4, height: 14 }).radius(2).fill('#1A73E8').margin({ right: 8 })
        Text(title).fontSize(15).fontWeight(600).fontColor('#202124')
      }.width('100%')

      Text(content).fontSize(14).lineHeight(24).fontWeight(500).fontColor('#5F6368').textAlign(TextAlign.Start).width('100%')
    }.padding({ bottom: 8 })
  }

  getBehaviorAnalysis(): string {
    if (this.hourlyData.length === 0 || this.maxTempObj.temp === 0) return "解析序列数据...";
    // ... [原分析逻辑完全保留不动] ...
    let totalSteps = 0; let sumTemp = 0; let activeHours = 0; let tempValues: number[] = []; let stepValues: number[] = [];
    let crepuscularSteps = 0; let deepNightSteps = 0; let noonSteps = 0; let morningSteps = 0; let sedentaryStreak = 0;
    let maxSedentaryStreak = 0; let highIntensityHours = 0; let moderateIntensityHours = 0;

    this.hourlyData.forEach((d, index) => {
      totalSteps += d.steps; sumTemp += d.temp; tempValues.push(d.temp); stepValues.push(d.steps);
      if (d.steps > 20) activeHours++;
      if (d.steps > 800) highIntensityHours++;
      if (d.steps > 300 && d.steps <= 800) moderateIntensityHours++;
      if ((d.hour >= 4 && d.hour <= 8) || (d.hour >= 17 && d.hour <= 21)) crepuscularSteps += d.steps;
      else if (d.hour >= 0 && d.hour < 4) deepNightSteps += d.steps;
      else if (d.hour >= 11 && d.hour <= 15) noonSteps += d.steps;
      else if (d.hour >= 8 && d.hour < 11) morningSteps += d.steps;
      if (d.steps < 30) { sedentaryStreak++; maxSedentaryStreak = Math.max(maxSedentaryStreak, sedentaryStreak); } else { sedentaryStreak = 0; }
    });
    const avgTemp = sumTemp / this.hourlyData.length; const maxTemp = Math.max(...tempValues); const minTemp = Math.min(...tempValues); const tempRange = maxTemp - minTemp;
    let squareDiffs = tempValues.map(v => Math.pow(v - avgTemp, 2));
    let tempStdDev = Math.sqrt(squareDiffs.reduce((a, b) => a + b, 0) / tempValues.length);
    let report: string[] = [];

    const crepuscularRatio = (crepuscularSteps / (totalSteps || 1) * 100);
    const nightLevel = (deepNightSteps / (totalSteps || 1) * 100);
    let rhythmDesc = "";
    if (crepuscularRatio > 55) rhythmDesc = `表现出典型的晨昏高活跃特征，${crepuscularRatio.toFixed(1)}% 的活动集中在光线转换期，这是宠物最原始最健康的生理节律。`;
    else if (nightLevel > 40) rhythmDesc = `深夜活跃度高达 ${nightLevel.toFixed(1)}%，可能存在日夜颠倒现象，建议白天增加环境丰富度以消耗精力。`;
    else rhythmDesc = `作息趋于家养化，全天活跃分布均匀，与人类生活作息融合度较高。`;
    report.push(`【昼夜节律】\n${rhythmDesc}`);

    let energyDesc = `今日消耗约 ${(totalSteps * 0.055).toFixed(1)} kcal 运动热量。`;
    if (highIntensityHours >= 2) energyDesc += `检测到 ${highIntensityHours} 次短时高爆发运动，心肺激活状态良好。`;
    else if (activeHours < 5) energyDesc += `有效活动时长仅 ${activeHours} 小时，处于极低代谢范畴，警惕长期缺乏运动导致的体脂率上升。`;
    report.push(`【能量代谢】\n${energyDesc}`);

    let sleepDesc = "";
    if (maxSedentaryStreak >= 6 && maxSedentaryStreak <= 10) sleepDesc = `最长静止链为 ${maxSedentaryStreak} 小时，符合宠物的深度睡眠周期，说明睡眠环境具有足够的安全性。`;
    else if (maxSedentaryStreak > 12) sleepDesc = `警告：检测到超长静止 (${maxSedentaryStreak}h)，若非设备脱落，需关注宠物是否出现精神萎靡或食欲减退。`;
    else sleepDesc = `静止链条破碎，缺乏长时深度睡眠，可能存在环境噪音干扰或身体不适。`;
    report.push(`【睡眠质量】\n${sleepDesc}`);

    let thermalDesc = "";
    if (tempStdDev < 0.12) thermalDesc = `体温标准差 ${tempStdDev.toFixed(2)}，热调节中枢表现极佳，身体处于高度稳态。`;
    else if (tempStdDev > 0.45) thermalDesc = `波动系数偏高 (${tempStdDev.toFixed(2)})，宠物可能正在经历频繁的情绪起伏或剧烈的环境温差切换。`;
    else thermalDesc = `体温随生物钟呈规律性波动，均值稳定在 ${avgTemp.toFixed(1)}℃。`;
    report.push(`【热稳态评估】\n${thermalDesc}`);

    let couplingDesc = "";
    const stepPeakHour = this.maxStepsObj.hour;
    const tempAtStepPeak = this.hourlyData.find(d => d.hour === stepPeakHour)?.temp || 0;
    if (tempAtStepPeak > avgTemp + 0.3) couplingDesc = `运动升温反馈明显，在 ${stepPeakHour}:00 运动达峰时体温同步上扬，属于健康的代谢热传导。`;
    else couplingDesc = `运动与产热关联度一般，宠物可能具有较强的体表散热能力或当日运动强度不足以引起核心温升。`;
    report.push(`【运动产热耦合】\n${couplingDesc}`);

    let recoveryDesc = "暂未捕捉到高强度后的降温序列。";
    this.hourlyData.forEach((d, i) => {
      if (i > 0 && this.hourlyData[i-1].steps > 800) {
        const drop = this.hourlyData[i-1].temp - d.temp;
        if (drop > 0.2) recoveryDesc = `运动后降温速率良好，能在 1 小时内迅速散出多余热量。`;
        else recoveryDesc = `高强度运动后体温回落缓慢，建议在宠物剧烈运动后提供充足的饮水。`;
      }
    });
    report.push(`【热恢复效能】\n${recoveryDesc}`);

    let envDesc = "";
    if (noonSteps < 50 && maxTemp > 39.1) envDesc = `午间低活动状态下出现体温峰值，提示宠物对环境气温较为敏感，需确保正午时分室内通风良好。`;
    else envDesc = `环境适应性良好，未见受热浪引起的非运动性升温。`;
    report.push(`【环境压力敏感度】\n${envDesc}`);

    let anomalyDesc = "未发现显著的行为背离现象。";
    if (this.maxTempObj.temp > 39.3 && this.hourlyData.find(d => d.hour === this.maxTempObj.hour)!.steps < 100) {
      anomalyDesc = `【高危预警】${this.maxTempObj.hour}:00 出现高温度低活动背离，在几乎静止的状态下体温飙升，强烈建议排查是否发生感染或应激。`;
    }
    report.push(`【病理行为监测】\n${anomalyDesc}`);

    const activeBreadth = (activeHours / 24 * 100).toFixed(1);
    let breadthDesc = "";
    if (activeHours > 10) breadthDesc = `活跃广度达 ${activeBreadth}%，宠物全天参与度极高，行为活泼。`;
    else breadthDesc = `活跃广度仅 ${activeBreadth}%，生活模式高度集中化，可能存在固定的活动真空期。`;
    report.push(`【活跃广度】\n${breadthDesc}`);

    let behaviorWarning = "";
    if (noonSteps > totalSteps * 0.35) behaviorWarning = `在午间检测到非正常的活跃：该时段本应是休眠期。请排查是否有阳光直射窝部或窗外噪音干扰。`;
    else behaviorWarning = "今日并未触发异常活跃预警。";
    report.push(`【环境干扰监测】\n${behaviorWarning}`);

    let strategy = "";
    if (tempRange > 1.2) strategy = "今日体温摆幅过大，建议检查室内温控系统稳定性。";
    else if (totalSteps < 1500) strategy = "运动量未达标，建议今晚增加 15 分钟的互动，激活宠物的捕食本能。";
    else if (avgTemp > 39.0) strategy = "平均体温位于高值区，请确认饮水机水位并观察排尿情况。";
    else strategy = "各项数据均在理想区间，请继续保持当前的科学饲养节奏。";
    report.push(`【综合建议】\n${strategy}`);

    return report.join('\n\n');
  }

  @Builder LegendItem(color: string, label: string) {
    Row() {
      Circle({ width: 8, height: 8 }).fill(color).margin({ right: 6 })
      Text(label).fontSize(12).fontWeight(600).fontColor('#5F6368').margin({ right: 16 })
    }
  }
}

@Component
struct StatDisplaySection {
  @Prop maxTempObj: HourlyMetric;
  @Prop maxStepsObj: HourlyMetric;
  @Prop peakActivityObj: HourlyMetric;

  build() {
    Column({ space: 12 }) {
      Text("分项统计").fontSize(18).fontWeight(700).fontColor('#202124').width('100%').margin({ left: 4 })

      this.StatRow(
        "日最高体温", `${this.maxTempObj.temp} ℃`, `出现于 ${this.maxTempObj.hour}:00`,
        this.maxTempObj.temp >= 39 ? "#EA4335" : "#1E8E3E", this.maxTempObj.temp >= 39 ? "#FCE8E6" : "#E6F4EA"
      )
      this.StatRow("每小时最高步数", `${this.maxStepsObj.steps} 步`, `出现于 ${this.maxStepsObj.hour}:00`, "#1A73E8", "#E8F0FE")
      this.StatRow("活跃巅峰占比", `${this.peakActivityObj.activeRatio}%`, `主要为 ${this.peakActivityObj.hour}:00 附近`, "#F29900", "#FEF7E0")
    }
  }

  @Builder StatRow(title: string, value: string, desc: string, color: string, bgColor: string) {
    Row() {
      Column({ space: 4 }) {
        Text(title).fontSize(15).fontWeight(600).fontColor('#202124')
        Text(desc).fontSize(12).fontWeight(500).fontColor('#5F6368')
      }.alignItems(HorizontalAlign.Start)
      Blank()
      Text(value).fontSize(16).fontWeight(700).fontColor(color).backgroundColor(bgColor)
        .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(8)
    }
    .width('100%').padding(20).backgroundColor('#FFFFFF').borderRadius(24)
    .border({ width: 1, color: '#F1F3F4' }).shadow({ radius: 10, color: 'rgba(0,0,0,0.02)', offsetY: 4 })
  }
}

@Component
struct MultiLineChart {
  @Prop @Watch('drawChart') data: HourlyMetric[] = [];
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  @State selectedIndex: number = -1;

  build() {
    Canvas(this.context)
      .onReady(() => { if (this.data.length > 0) this.drawChart(); })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down || event.type === TouchType.Move) {
          let x = event.touches[0].x;
          let padding = 20; let cW = this.context.width - padding * 2; let stepX = cW / (this.data.length - 1);
          let index = Math.round((x - padding) / stepX);
          if (index >= 0 && index < this.data.length) { this.selectedIndex = index; this.drawChart(); }
        }
      })
  }

  private drawChart() {
    if (!this.data || this.data.length === 0) return;
    let w = this.context.width; let h = this.context.height; let padding = 20;
    let cW = w - padding * 2; let cH = h - padding * 2; let stepX = cW / (this.data.length - 1);
    this.context.clearRect(0, 0, w, h);

    // 第一层：画阴影底色区
    this.context.fillStyle = 'rgba(250, 192, 0, 0.1)';
    this.context.beginPath();
    this.context.moveTo(padding, h - padding);
    this.data.forEach((d, i) => { this.context.lineTo(padding + i * stepX, h - padding - (d.activeRatio / 100) * cH); });
    this.context.lineTo(w - padding, h - padding);
    this.context.fill();

    // 第二层：画步数柱状图
    this.data.forEach((d, i) => {
      this.context.fillStyle = this.selectedIndex === i ? 'rgba(26, 115, 232, 0.8)' : 'rgba(26, 115, 232, 0.2)';
      let barH = (d.steps / 2000) * cH;
      this.context.fillRect(padding + i * stepX - 4, h - padding - barH, 8, barH);
    });

    // 第三层：画体温主折线
    this.context.strokeStyle = '#1E8E3E';
    this.context.lineWidth = 3;
    this.context.beginPath();
    this.data.forEach((d, i) => {
      let x = padding + i * stepX; let y = h - padding - ((d.temp - 37) / 4) * cH;
      if (i === 0) this.context.moveTo(x, y); else this.context.lineTo(x, y);
    });
    this.context.stroke();

    // 第四层：画所有绿色圆圈
    this.data.forEach((d, i) => {
      let x = padding + i * stepX; let y = h - padding - ((d.temp - 37) / 4) * cH;
      this.context.fillStyle = '#FFF';
      this.context.beginPath();
      this.context.arc(x, y, 4, 0, Math.PI * 2);
      this.context.fill();
      this.context.strokeStyle = '#1E8E3E';
      this.context.stroke();
    });

    // 第五层（最顶层）：画 Tooltip 弹窗
    if (this.selectedIndex !== -1 && this.data[this.selectedIndex]) {
      let d = this.data[this.selectedIndex];
      let x = padding + this.selectedIndex * stepX;
      let y = h - padding - ((d.temp - 37) / 4) * cH;
      this.drawTooltip(d, x, y, h, padding, cH);
    }
  }

  private drawTooltip(d: HourlyMetric, x: number, y: number, canvasH: number, padding: number, cH: number) {
    this.context.setLineDash([6, 4]); this.context.strokeStyle = 'rgba(0,0,0,0.15)'; this.context.lineWidth = 1.5;
    this.context.beginPath(); this.context.moveTo(x, padding); this.context.lineTo(x, canvasH - padding); this.context.stroke();
    this.context.setLineDash([]);

    let boxW = 120; let boxH = 105; let boxX = x - boxW / 2; let boxY = y - boxH - 15;
    if (boxX < 5) boxX = 5; if (boxX + boxW > this.context.width - 5) boxX = this.context.width - boxW - 5;
    if (boxY < 5) boxY = y + 20;

    this.context.shadowBlur = 10; this.context.shadowColor = 'rgba(0,0,0,0.15)';
    this.context.fillStyle = 'rgba(32, 33, 36, 0.95)';
    this.context.beginPath(); this.context.roundRect(boxX, boxY, boxW, boxH, 12); this.context.fill();
    this.context.shadowBlur = 0; this.context.textAlign = 'left';

    this.context.fillStyle = '#9AA0A6'; this.context.font = '50px sans-serif';
    this.context.fillText((d.hour < 10 ? '0' + d.hour : d.hour) + ":00", boxX + 12, boxY + 25);
    this.context.fillStyle = d.temp >= 39 ? '#EA4335' : '#81C995'; this.context.font = 'bold 50px sans-serif';
    this.context.fillText(`${d.temp}℃`, boxX + 12, boxY + 52);
    this.context.fillStyle = '#FFFFFF'; this.context.font = '40px sans-serif';
    this.context.fillText(`${d.steps} 步`, boxX + 12, boxY + 75);
    this.context.fillStyle = '#FDE293'; this.context.font = '40px sans-serif';
    this.context.fillText(`活动率 ${d.activeRatio}%`, boxX + 12, boxY + 95);
  }
}