import { router, promptAction } from '@kit.ArkUI';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';

interface PublishResponse {
  code: number;
  msg: string;
}

@Entry
@Component
struct MomentsPublish {
  @State content: string = '';
  @State imageUris: string[] = [];
  @State isPublishing: boolean = false;

  // --- 极光流动动画状态 ---
  @State greenPosX: string = '-30%';
  @State greenPosY: string = '-15%';
  @State bluePosX: string = '20%';
  @State bluePosY: string = '60%';

  private serverUrl: string = '';

  aboutToAppear() {
    this.startAuroraAnimation();
  }

  // 启动背景流动动画
  startAuroraAnimation() {
    animateTo({
      duration: 8000,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    }, () => {
      this.greenPosX = '-15%';
      this.greenPosY = '-5%';
      this.bluePosX = '5%';
      this.bluePosY = '50%';
    });
  }

  async selectImages() {
    try {
      let photoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      photoSelectOptions.maxSelectNumber = 9 - this.imageUris.length;

      let photoPicker = new photoAccessHelper.PhotoViewPicker();
      let result = await photoPicker.select(photoSelectOptions);
      if (result && result.photoUris.length > 0) {
        this.imageUris = this.imageUris.concat(result.photoUris);
      }
    } catch (err) {
      console.error("图片选择失败", err);
    }
  }

  async uriToBase64(uri: string): Promise<string> {
    try {
      const file: fs.File = await fs.open(uri, fs.OpenMode.READ_ONLY);
      let buffer: ArrayBuffer;
      try {
        const stat: fs.Stat = await fs.stat(file.fd);
        buffer = new ArrayBuffer(stat.size);
        if (await fs.read(file.fd, buffer) !== stat.size) {
          return '';
        }
      } finally {
        await fs.close(file);
      }

      const base64Helper: util.Base64Helper = new util.Base64Helper();
      const base64Str: string = await base64Helper.encodeToString(new Uint8Array(buffer));
      return 'data:image/jpeg;base64,' + base64Str;
    } catch (e) {
      return '';
    }
  }

  async handlePublish() {
    if (!this.content && this.imageUris.length === 0) {
      promptAction.showToast({ message: '写点什么再发布吧' });
      return;
    }

    const content: string = this.content;
    const imageUris: string[] = this.imageUris.slice();
    this.isPublishing = true;
    let pref = await preferences.getPreferences(getContext(this), 'user_store');
    let token = await pref.get('token', '') as string;

    let base64Images: string[] = [];
    for (const uri of imageUris) {
      let b64 = await this.uriToBase64(uri);
      if (b64) base64Images.push(b64);
    }

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(this.serverUrl, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: {
          "token": token,
          "action": "publish",
          "content": content,
          "images": base64Images
        },
        expectDataType: http.HttpDataType.OBJECT
      });

      let resData = response.result as PublishResponse;

      if (resData.code === 200) {
        promptAction.showToast({ message: '发布成功！' });
        router.back();
      } else {
        promptAction.showToast({ message: resData.msg });
      }
    } catch (err) {
      promptAction.showToast({ message: '网络错误，请检查服务器' });
    } finally {
      this.isPublishing = false;
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // ==========================================
      // 【极光流体背景层】
      // ==========================================
      Column().width('100%').height('100%').backgroundColor('#F7F9F8')

      Column()
        .width('120%').aspectRatio(1)
        .position({ x: this.greenPosX, y: this.greenPosY })
        .radialGradient({
          center: ['50%', '50%'], radius: '50%',
          colors: [['rgba(168, 224, 99, 0.45)', 0.0], ['rgba(168, 224, 99, 0.0)', 1.0]]
        })

      Column()
        .width('110%').aspectRatio(1)
        .position({ x: this.bluePosX, y: this.bluePosY })
        .radialGradient({
          center: ['50%', '50%'], radius: '50%',
          colors: [['rgba(86, 204, 242, 0.4)', 0.0], ['rgba(86, 204, 242, 0.0)', 1.0]]
        })

      // ==========================================
      // 【主体内容层】
      // ==========================================
      Column() {
        // --- 顶部控制栏 ---
        Row() {
          Text('取消')
            .fontSize(16)
            .fontColor('#7F8C8D')
            .padding({ top: 10, bottom: 10, right: 20 })
            .onClick(() => router.back())

          Blank()

          // 渐变药丸发布按钮
          Button(this.isPublishing ? '发送中' : '发表')
            .backgroundColor(Color.Transparent)
            .linearGradient(this.isPublishing ? { angle: 135, colors: [['#A0AAB2', 0.0], ['#7F8C8D', 1.0]] } : { angle: 135, colors: [['#60B664', 0.0], ['#439B47', 1.0]] })
            .fontColor(Color.White)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .height(34)
            .padding({ left: 18, right: 18 })
            .borderRadius(999)
            .shadow({ radius: 8, color: this.isPublishing ? 'transparent' : 'rgba(67, 155, 71, 0.3)', offsetY: 2 })
            .enabled(!this.isPublishing)
            .onClick(() => this.handlePublish())
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 45, bottom: 10 })
        .zIndex(10)

        // --- 悬浮毛玻璃输入面板 ---
        Column() {
          // 文本输入区
          TextArea({ placeholder: '分享宠物的奇妙瞬间...', text: this.content })
            .height(130) // 高度微调得更精致
            .backgroundColor(Color.Transparent)
            .fontSize(16)
            .fontColor('#2C3E50')
            .placeholderColor('#A0AAB2')
            .padding({ left: 12, right: 12, top: 16, bottom: 8 })
            .onChange((val) => this.content = val)

          // 选图九宫格区
          Grid() {
            ForEach(this.imageUris, (uri: string, index: number) => {
              GridItem() {
                Stack({ alignContent: Alignment.TopEnd }) {
                  Image(uri)
                    .width('100%')
                    .aspectRatio(1)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(10) // 圆角调和一点

                  // 毛玻璃删除按钮
                  Text('✕')
                    .fontSize(12)
                    .fontColor(Color.White)
                    .backgroundColor('rgba(0, 0, 0, 0.4)')
                    .backgroundBlurStyle(BlurStyle.Thin)
                    .borderRadius(12)
                    .width(24).height(24)
                    .textAlign(TextAlign.Center)
                    .margin(6)
                    .onClick(() => {
                      this.imageUris.splice(index, 1);
                    })
                }
              }
            })

            // 添加图片的按钮
            if (this.imageUris.length < 9) {
              GridItem() {
                Column() {
                  Text('+')
                    .fontSize(36)
                    .fontColor('#8A9A90') // 稍深的灰绿色，对比度更好
                    .fontWeight(FontWeight.Lighter)
                    .margin({ bottom: 2 }) // 微调视觉中心
                }
                .width('100%')
                .aspectRatio(1)
                .backgroundColor('rgba(255, 255, 255, 0.4)') // 略带白底增加对比
                // 【核心修改】虚线边框，视觉上绝对清晰，并且极具高级感
                .border({ width: 1.5, color: '#C5D0C8', style: BorderStyle.Dashed })
                .borderRadius(10)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .onClick(() => this.selectImages())
              }
            }
          }
          .columnsTemplate('1fr 1fr 1fr')
          .columnsGap(10).rowsGap(10)
          .padding({ left: 16, right: 16, bottom: 16, top: 8 })
        }
        .width('92%')
        .margin({ top: 10 })
        .backgroundColor('rgba(255, 255, 255, 0.65)')
        .backgroundBlurStyle(BlurStyle.Thin)
        .borderRadius(20)
        .border({ width: 1.5, color: 'rgba(255, 255, 255, 0.9)' })
        .shadow({ radius: 20, color: 'rgba(0, 0, 0, 0.04)', offsetY: 6 })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}