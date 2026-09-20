import { ConfigManager } from './utils/ConfigManager';
import common from '@ohos.app.ability.common';
import http from '@ohos.net.http';
import hilog from '@ohos.hilog';
import emitter from '@ohos.events.emitter';
import promptAction from '@ohos.promptAction';
import router from '@ohos.router';

interface StatusConfig {
  text: string;
  color: string;
  icon: string;
}

interface AmapWeatherLive {
  temperature: string;
  weather: string;
  humidity: string;
  city: string;
}

interface AmapWeatherResponse {
  status: string;
  lives: Array<AmapWeatherLive>;
}

@Entry
@Component
struct HealthPage {
  @StorageLink('ntcTemp') temp: number = 38.0;
  @StorageLink('humidity') humidity: number = 45.0;
  @StorageLink('stepCount') stepCount: number = 1644;
  @StorageLink('motionStatus') motionStatus: number = 3;
  @StorageLink('jumpCount') jumpCount: number = 1;
  @StorageLink('moveDuration') moveDuration: number = 6.7;
  @StorageLink('restDuration') restDuration: number = 4.1;
  @StorageLink('battery') battery: number = 85;
  @StorageLink('currentTemp') amapTemp: string = "--";
  @StorageLink('currentHumidity') amapHumidity: string = "--";
  @StorageLink('currentWeather') amapWeather: string = "加载中";
  @StorageLink('currentCity') amapCity: string = "未知";

  private readonly AMAP_KEY: string = '';
  private context = getContext(this) as common.UIAbilityContext;

  async fetchWeather() {
    let httpRequest = http.createHttp();
    try {
      const cityCode = await ConfigManager.getCityCode(this.context);
      let url = `https://restapi.amap.com/v3/weather/weatherInfo?key=${this.AMAP_KEY}&city=${cityCode}&extensions=base`;

      let resp = await httpRequest.request(url, { method: http.RequestMethod.GET });

      if (resp.responseCode === 200) {
        let result = JSON.parse(resp.result as string) as AmapWeatherResponse;
        if (result.status === "1" && result.lives?.length > 0) {
          let live = result.lives[0];

          this.amapTemp = live.temperature;
          this.amapHumidity = live.humidity;
          this.amapWeather = live.weather;
          this.amapCity = live.city;

          AppStorage.setOrCreate('currentTemp', this.amapTemp);
          AppStorage.setOrCreate('currentHumidity', this.amapHumidity);
        }
      }
    } catch (err) {
      hilog.error(0x0000, 'HealthPage', '获取天气失败: ' + JSON.stringify(err));
    } finally {
      httpRequest.destroy();
    }
  }

  async aboutToAppear() {
    await this.fetchWeather();
  }

  private getActiveRatio(): number {
    const total = this.moveDuration + this.restDuration;
    return total > 0 ? (this.moveDuration / total) * 100 : 0;
  }

  private getStatusConfig(): StatusConfig {
    if (this.temp >= 39.1) {
      return { text: "温度警报", color: "#FF4D4F", icon: '⚠️' };
    }
    if (this.motionStatus === 3) {
      return { text: "剧烈运动", color: "#FF4500", icon: '' };
    } else if (this.motionStatus === 1) {
      return { text: "活跃运动", color: "#32CD32", icon: '' };
    } else {
      return { text: "静止小憩", color: "#1E90FF", icon: '💤' };
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column().width('100%').height('100%').backgroundColor('#F0F2F5')

      Scroll() {
        Column({ space: 20 }) {

          // --- 顶部导航栏 ---
          Row() {
            Image($r('app.media.previous'))
              .width(24)
              .height(24)
              .onClick(() => {
                router.back();
              })
            Text("   宠物健康").fontSize(24).fontWeight(FontWeight.Bold).fontColor('#2B2B2B')
            Blank()
            Row() {
              Text(`电量 ${this.battery}%`).fontSize(14).fontWeight(FontWeight.Medium)
            }
            .backgroundColor('#FFFFFF')
            .padding({ left: 10, right: 10, top: 5, bottom: 4 })
            .borderRadius(12)
          }
          .width('100%')
          .padding({ left: 25, right: 25 })
          .margin({ top: 45 })
          .alignItems(VerticalAlign.Center)

          // --- 渐变核心状态卡片 ---
          Column() {
            Row() {
              Column({ space: 8 }) {
                Text(this.getStatusConfig().text)
                  .fontSize(16)
                  .fontColor('rgba(255,255,255,0.8)')
                Text(this.temp >= 39.1 ? this.getStatusConfig().icon + " 体温过高" : this.getStatusConfig().icon + " 实时监测")
                  .fontSize(26)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }.alignItems(HorizontalAlign.Start)

              Blank()

              Stack() {
                DataPanel({ values: [this.getActiveRatio()], max: 100, type: DataPanelType.Circle })
                  .width(75).height(75)
                Text(`${Math.round(this.getActiveRatio())}%`).fontSize(12).fontColor('#FFF')
              }
              Stack() {
                Circle({ width: 18, height: 18 })
                  .fill('rgba(255,255,255,0.2)')
                Text("i")
                  .fontSize(12)
                  .fontColor('#FFFFFF')
                  .fontWeight(FontWeight.Bold)
                  .fontStyle(FontStyle.Italic)
              }
              .onClick(() => {
                promptAction.showDialog({
                  title: '活跃比例说明',
                  message: '该数值反映了宠物当天的活动量占比。\n\n公式：活跃 / (活跃 + 休息)\n\n百分比越高代表宠物今日越活泼',
                  buttons: [{ text: '知道了', color: '#000000' }]
                });
              })
              .offset({ y: -0,x: -15 })
            }
            .alignItems(VerticalAlign.Center)
            .width('100%')

            Rect().width('100%').height(1).fill('rgba(255,255,255,0.15)').margin({ top: 20, bottom: 20 })

            Row() {
              this.QuickStat("今日步数", this.stepCount.toString())
              this.QuickStat("活跃时长", this.moveDuration.toFixed(1))
              this.QuickStat("跳跃次数", this.jumpCount.toString())
            }.width('100%').justifyContent(FlexAlign.SpaceAround)
          }
          .width('92%')
          .padding(25)
          .borderRadius(28)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [[this.getStatusConfig().color, 0.0], ['#1A1A1A', 1.0]]
          })
          .shadow({
            radius: 30,
            color: this.temp >= 39.1 ? 'rgba(255, 77, 79, 0.2)' : 'rgba(0,0,0,0.2)',
            offsetY: 10
          })
          .animation({ duration: 400, curve: Curve.Sharp })

          // 🌟 核心修改点：全新聚合环境双卡片
          Row({ space: 12 }) {
            // 温度聚合卡片 (主: 硬件传感器体温, 副: 天气API室外温度)
            this.CombinedEnvCard(
              "宠物体温",
              this.temp.toFixed(1), "℃", this.temp > 39.1 ? "#FF5252" : "#4CAF50",
              "室外环境",
              isNaN(parseFloat(this.amapTemp)) ? "--" : parseFloat(this.amapTemp).toFixed(1), "℃"
            )

            // 湿度聚合卡片 (主: 硬件传感器湿度, 副: 天气API室外湿度)
            this.CombinedEnvCard(
              "体感湿度",
              this.humidity.toFixed(0), "%", "#2196F3",
              "室外天气",
              isNaN(parseFloat(this.amapHumidity)) ? "--" : parseFloat(this.amapHumidity).toFixed(0), "%"
            )
          }.width('92%').margin({ top: 5, bottom: 5 })


          // --- 行为记录及其他 ---
          Column({ space: 12 }) {
            Button("健康档案及分析中心").width('70%').height(50).backgroundColor('#ffe5fce7').margin({ top: 3, bottom: 3 })
              .fontSize(17).fontColor('#ff3c3c3c').borderRadius(20).onClick(() => { router.push({ url: "pages/HealthHistoryPage" }); });

            Text("行为记录")
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .width('100%')
              .margin({ left: 5, bottom: 5 })

            this.DetailItem("今日累计步数", `${this.stepCount} 步`, "根据GPS位移计算")
            this.DetailItem("有效运动时长", `${this.moveDuration.toFixed(1)} min`, "包含行走与跑动时间")
            this.DetailItem("休息/睡眠时长", `${this.restDuration.toFixed(1)} min`, "宠物当前状态平稳")
            this.DetailItem("跳跃次数", `${this.jumpCount} 次`, "监测到瞬间高加速度动作")

          }
          .width('92%')
          .margin({ bottom: 40 })

        }
        .width('100%')
      }
      .scrollBar(BarState.Off)
    }
  }


  // ==========================================
  // UI Builder 构建函数区
  // ==========================================

  @Builder QuickStat(label: string, value: string) {
    Column({ space: 5 }) {
      Text(value).fontSize(22).fontWeight(FontWeight.Bold).fontColor('#FFF')
      Text(label).fontSize(12).fontColor('rgba(255,255,255,0.6)')
    }
  }

  // 🌟 全新设计的聚合信息卡片 (主副双层级)
  @Builder CombinedEnvCard(
    title: string,
    mainValue: string, mainUnit: string, mainColor: string,
    subTitle: string, subValue: string, subUnit: string
  ) {
    Column() {
      // 左上：主标题
      Row() {
        Text(title).fontSize(14).fontWeight(600).fontColor('#5F6368')
      }.width('100%').justifyContent(FlexAlign.Start)

      // 左中：核心数据
      Row() {
        Text(mainValue).fontSize(34).fontWeight(700).fontColor(mainColor)
        Text(mainUnit).fontSize(16).fontWeight(700).fontColor(mainColor).margin({ left: 4, top: 12 })
      }.width('100%').justifyContent(FlexAlign.Start).margin({ top: 4 })

      Blank()

      // 右下：环境对比数据 (弱化展示)
      Row() {
        Text(`${subTitle} `).fontSize(11).fontWeight(500).fontColor('#9AA0A6')
        Text(`${subValue}${subUnit}`).fontSize(12).fontWeight(700).fontColor('#80868B')
      }.width('100%').justifyContent(FlexAlign.End)
    }
    .height(125)
    .layoutWeight(1)
    .backgroundColor('#FFFFFF')
    .padding(16)
    .borderRadius(24)
    .shadow({ radius: 12, color: 'rgba(0,0,0,0.04)', offsetY: 6 })
  }

  @Builder DetailItem(title: string, value: string, desc: string) {
    Row() {
      Column({ space: 4 }) {
        Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#333')
        Text(desc).fontSize(12).fontColor('#999')
      }.alignItems(HorizontalAlign.Start)
      Blank()
      Text(value).fontSize(16).fontWeight(FontWeight.Bold).fontColor('#2B2B2B')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFF')
    .borderRadius(20)
  }
}