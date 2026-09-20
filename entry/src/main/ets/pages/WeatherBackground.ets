@Component
export struct WeatherBackground {
  @StorageProp('currentWeather') currentWeather: string = '晴';
  videoController: VideoController = new VideoController();

  @State sunOpacity: number = 0;
  @State cloudOpacity: number = 0;
  @State videoOpacity: number = 0;

  @Watch('onWeatherChange') @StorageProp('currentWeather') weatherWatch: string = '晴';

  aboutToAppear() {
    this.onWeatherChange();
  }

  onWeatherChange() {
    const isRain = this.currentWeather.includes('雨');
    const isCloudy = this.currentWeather.includes('云') || this.currentWeather.includes('阴');
    const isSunny = !isRain && !isCloudy;

    if (isRain) {
      this.videoController.start();
    } else {
      this.videoController.pause();
    }

    animateTo({ duration: 3000, curve: 'easeInOut' }, () => {
      this.videoOpacity = isRain ? 1 : 0;
      this.cloudOpacity = isCloudy ? 1 : 0;
      this.sunOpacity = isSunny ? 1 : 0;
    })
  }

  build() {
    Stack() {
      Image($r('app.media.bgroom'))
        .width('100%').height('100%').objectFit(ImageFit.Fill)
        .opacity(this.sunOpacity)

      Image($r('app.media.bg_cloudy'))
        .width('100%').height('100%').objectFit(ImageFit.Fill)
        .opacity(this.cloudOpacity)

      Video({
        src: $rawfile('rain_bg.mp4'),
        currentProgressRate: 1,
        controller: this.videoController
      })
        .width('100%').height('100%').objectFit(ImageFit.Fill)
        .autoPlay(this.currentWeather.includes('雨'))
        .loop(true)
        .controls(false)
        .muted(true)
        .opacity(this.videoOpacity)
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}