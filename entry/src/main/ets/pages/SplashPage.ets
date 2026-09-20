import router from '@ohos.router';

@Entry
@Component
struct SplashPage {
  private controller: VideoController = new VideoController();

  build() {
    Stack() {
      Image($r('app.media.cat_foreground1'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
      Video({
        src: $rawfile('invideo.mp4'),
        controller: this.controller
      })

        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .autoPlay(true)
        .controls(false)
        .muted(true)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .onFinish(() => {
          this.jumpToMain();
        })

        .onError(() => {
          this.jumpToMain();
        })

    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
  }
  private jumpToMain() {
    router.replaceUrl({
      url: 'pages/Index'
    });
  }
}