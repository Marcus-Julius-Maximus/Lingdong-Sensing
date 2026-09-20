
import { ConfigManager } from './utils/ConfigManager';
import common from '@ohos.app.ability.common';
import http from '@ohos.net.http';
import hilog from '@ohos.hilog';
import emitter from '@ohos.events.emitter';

interface AmapWeatherLive {
  province: string;
  city: string;
  adcode: string;
  weather: string;
  temperature: string;
  winddirection: string;
  windpower: string;
  humidity: string;
  reporttime: string;
}

interface AmapWeatherResponse {
  status: string;
  count: string;
  info: string;
  infocode: string;
  lives: Array<AmapWeatherLive>;
}

@Component
export struct WeatherFloatCard {
  private readonly AMAP_KEY: string = 'addc28f64107e3eeb7798b269a2efaac';
  private context = getContext(this) as common.UIAbilityContext;

  @State temp: string = "--";
  @State weather: string = "加载中";
  @State humidity: string = "--";
  @State city: string = "未知城市";
  @State currentCityCode: string = '110000';

  private updateTimer: number = -1;

  async aboutToAppear() {
    await this.loadCityAndFetch();

    let innerEvent: emitter.InnerEvent = {
      eventId: 1
    };

    emitter.on(innerEvent, () => {
      hilog.info(0x0000, 'WeatherCard', '收到更新信号开始刷新...');
      this.loadCityAndFetch();
    });
    this.updateTimer = setInterval(() => {
      this.getRealtimeWeather();
    }, 1800000);
  }

  aboutToDisappear() {
    if (this.updateTimer !== -1) {
      clearInterval(this.updateTimer);
    }
    emitter.off(1);
  }

  async loadCityAndFetch() {
    try {
      this.currentCityCode = await ConfigManager.getCityCode(this.context);
      hilog.info(0x0000, 'WeatherCard', `读取到城市代码: ${this.currentCityCode}`);
      await this.getRealtimeWeather();
    } catch (err) {
      hilog.error(0x0000, 'WeatherCard', '加载城市配置失败');
    }
  }

  async getRealtimeWeather() {
    let httpRequest = http.createHttp();
    let url = `https://restapi.amap.com/v3/weather/weatherInfo?key=${this.AMAP_KEY}&city=${this.currentCityCode}&extensions=base`;

    try {
      let resp = await httpRequest.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Content-Type': 'application/json' }
      });

      if (resp.responseCode === 200) {
        let result = JSON.parse(resp.result as string) as AmapWeatherResponse;

        if (result.status === "1" && result.lives && result.lives.length > 0) {
          let live = result.lives[0];
          this.temp = live.temperature;
          this.weather = live.weather;
          this.humidity = live.humidity;
          this.city = live.city;
          AppStorage.setOrCreate('currentWeather', this.weather);
          AppStorage.setOrCreate('currentTemp', this.temp);
          AppStorage.setOrCreate('currentHumidity', this.humidity);
          AppStorage.setOrCreate('currentCity', this.city);

        } else {
          hilog.warn(0x0000, 'WeatherCard', '接口返回数据异常');
        }
      }
    } catch (err) {
      hilog.error(0x0000, 'WeatherCard', '请求天气服务失败: ' + JSON.stringify(err));
      this.weather = "网络错误";
    } finally {
      httpRequest.destroy();
    }
  }

  build() {
    Column({ space: 5 }) {
      Row() {
        Text("📍 " + this.city)
          .fontSize(14)
          .fontColor('#CCFFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(this.weather)
          .fontSize(14)
          .fontColor('#AAFFFFFF')
          .margin({ left: 5 })
      }
      .width('100%')

      Row() {
        Text(`${this.temp}°C`)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#AAFFFFFF')

        Column() {
          Text(`湿度: ${this.humidity}%`)
            .fontSize(12)
            .fontColor('#AAFFFFFF')


        }
        .alignItems(HorizontalAlign.End)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width(160)
    .padding(10)
    .backgroundColor('rgba(0, 0, 0, 0.4)')
    .borderRadius(12)
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: 1, color: 'rgba(255, 255, 255, 0.1)' })
    .margin({ top: 210, right: 190 })
  }
}