import hilog from '@ohos.hilog';

@Component
export struct PixelCat {
  @StorageLink('ntcTemp') @Watch('onTempChange') temp: number = 0;

  public onClickCat: () => void = () => {};
  @State catSource: Resource = $r('app.media.catlay');
  @State catPositionX: number = 50;
  @State isMoving: boolean = false;
  private moveDistance: number = 10;
  private catActivityTimer: number = 0;
  private catStepTimer: number = 0;

  onTempChange() {
    if (this.temp >= 39.1) {
      this.forceStopAndLay();
    } else {
      this.scheduleNextActionRandomly();
    }
  }


  private forceStopAndLay() {
    clearTimeout(this.catActivityTimer);
    clearInterval(this.catStepTimer);
    this.isMoving = false;
    animateTo({ duration: 600, curve: Curve.Linear }, () => {
      this.catSource = $r('app.media.catlay');
    });
  }

  aboutToAppear() {
    this.catSource = $r('app.media.catlay');
    if (this.temp < 39.1) {
      this.scheduleNextActionRandomly();
    }
  }

  aboutToDisappear() {
    clearTimeout(this.catActivityTimer);
    clearInterval(this.catStepTimer);
  }

  build() {
    Row() {
      Image(this.catSource)
        .width(200)
        .height('auto')
        .renderMode(ImageRenderMode.Original)
        .colorFilter(this.temp >= 39.1 ? [
          1, 0, 0, 0, 0.3,
          0, 1, 0, 0, 0,
          0, 0, 1, 0, 0,
          0, 0, 0, 1, 0
        ] : null)
        .scale((this.temp >= 39.1 && !this.isMoving) ? { x: 1.03, y: 1.03 } : { x: 1, y: 1 })
        .animation({
          duration: 1000,
          curve: Curve.EaseInOut,
          iterations: (this.temp >= 39.1 && !this.isMoving) ? -1 : 0,
          playMode: PlayMode.Alternate
        })
        .onClick(() => {
          if (this.onClickCat) {
            this.onClickCat();
          }
        })
    }
    .position({ x: this.catPositionX, y: '68%' })
    .animation({
      duration: 500,
      curve: Curve.EaseInOut
    })
  }

  private scheduleNextActionRandomly() {
    if (this.temp >= 39.1) return;

    let minRest = 5000;
    let maxRest = 10000;
    let randomDelay = Math.floor(Math.random() * (maxRest - minRest) + minRest);

    clearTimeout(this.catActivityTimer);
    this.catActivityTimer = setTimeout(() => {
      if (this.temp >= 39.1) return;

      let isRight = Math.random() > 0.5;
      let dir = isRight ? 'right' : 'left';
      this.performWalkRoutine(dir);
      this.scheduleNextActionRandomly();
    }, randomDelay);
  }

  private performWalkRoutine(initialDirection: string) {
    if (this.temp >= 39.1) {
      this.forceStopAndLay();
      return;
    }
    this.isMoving = true;
    clearInterval(this.catStepTimer);
    let currentDir = initialDirection;
    let currentStep = 0;
    const totalSteps = 6;

    this.catSource = currentDir === 'left' ? $r('app.media.cat_left_stand') : $r('app.media.cat_right_stand');

    this.catStepTimer = setInterval(() => {
      if (this.temp >= 39.1) {
        this.forceStopAndLay();
        return;
      }

      currentStep++;
      animateTo({ duration: 400, curve: Curve.Linear }, () => {
        if (currentDir === 'left' && this.catPositionX <= 0) {
          currentDir = 'right';
        } else if (currentDir === 'right' && this.catPositionX >= 160) {
          currentDir = 'left';
        }

        if (currentDir === 'left') {
          this.catSource = (currentStep % 2 === 1) ? $r('app.media.cat_left_step_l') : $r('app.media.cat_left_step_r');
          this.catPositionX -= this.moveDistance;
        } else {
          this.catSource = (currentStep % 2 === 1) ? $r('app.media.cat_right_step_l') : $r('app.media.cat_right_step_r');
          this.catPositionX += this.moveDistance;
        }
        this.catPositionX = Math.max(0, Math.min(160, this.catPositionX));
      });

      if (currentStep >= totalSteps) {
        clearInterval(this.catStepTimer);
        setTimeout(() => {
          if (this.temp >= 39.1) return;
          this.catSource = currentDir === 'left' ? $r('app.media.cat_left_stand') : $r('app.media.cat_right_stand');
          setTimeout(() => {
            animateTo({ duration: 600, curve: Curve.Linear }, () => {
              this.catSource = $r('app.media.catlay');
              this.isMoving = false;
            });
          }, 500);
        }, 500);
      }
    }, 700);
  }
}