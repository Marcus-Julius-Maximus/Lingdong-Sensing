import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';

interface BaseResponse {
  code: number;
  msg: string;
  data?: Object | null;
}

@Entry
@Component
struct ForgetPassword {
  @State account: string = '';
  @State verifyCode: string = '';
  @State newPassword: string = '';
  @State countdown: number = 0;
  @State isLoading: boolean = false;

  private serverUrl: string = '';

  // --- 发送验证码 (完全复用登录页逻辑) ---
  async sendVerifyCode() {
    if (!this.account) {
      promptAction.showToast({ message: '请先输入账号或邮箱' });
      return;
    }

    this.countdown = 60;
    let timer = setInterval(() => {
      if (this.countdown > 0) {
        this.countdown--;
      } else {
        clearInterval(timer);
      }
    }, 1000);

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(
        this.serverUrl + 'send_code.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: { "account": this.account },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as BaseResponse;
      if (resData.code !== 200) {
        promptAction.showToast({ message: resData.msg || '发送失败' });
        this.countdown = 0;
        clearInterval(timer);
      } else {
        promptAction.showToast({ message: '验证码已发送，请查收' });
      }
    } catch (err) {
      console.error(`[Code Error] ${JSON.stringify(err)}`);
      promptAction.showToast({ message: '网络错误，发送失败' });
      this.countdown = 0;
      clearInterval(timer);
    } finally {
      httpRequest.destroy();
    }
  }

  // --- 提交重置密码 ---
  async handleResetPassword() {
    if (!this.account || !this.verifyCode || !this.newPassword) {
      promptAction.showToast({ message: '所有字段均不能为空', bottom: 80 });
      return;
    }

    if (this.newPassword.length < 6) {
      promptAction.showToast({ message: '新密码不能少于6位', bottom: 80 });
      return;
    }

    this.isLoading = true;
    let httpRequest = http.createHttp();

    try {
      let response = await httpRequest.request(
        this.serverUrl + 'reset_password.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: {
            "account": this.account,
            "code": this.verifyCode,
            "newPassword": this.newPassword
          },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as BaseResponse;

      if (resData.code === 200) {
        promptAction.showToast({ message: '密码重置成功，请重新登录' });
        // 重置成功后返回登录页
        setTimeout(() => {
          router.back();
        }, 1500);
      } else {
        promptAction.showToast({ message: resData.msg || '重置失败' });
      }

    } catch (err) {
      console.error(`[Reset Error] ${JSON.stringify(err)}`);
      promptAction.showToast({ message: '网络错误请检查' });
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // --- 背景光影 ---
      Circle().width(350).height(350).fill('#F0F5FF').position({ x: '30%', y: '-10%' }).blur(80)
      Circle().width(250).height(250).fill('#F5EFFF').position({ x: '-20%', y: '15%' }).blur(80)

      Column() {
        // --- 顶部返回按钮 ---
        Row() {
          Text('返回')
            .fontColor('#007AFF')
            .fontSize(16)
            .padding({ top: 10, bottom: 10, right: 20 })
            .onClick(() => {
              router.back();
            })
        }
        .width('100%')
        .margin({ top: 40 })

        // --- 标题区 ---
        Column() {
          Text('重置密码')
            .fontSize(32)
            .fontWeight(800)
            .fontFamily('sans-serif')
            .fontColor('#1D1D1F')
            .margin({ bottom: 10 })
            .letterSpacing(0.5)

          Text('输入您的账号或邮箱来找回密码')
            .fontSize(15)
            .fontColor('#86868B')
            .lineHeight(22)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .margin({ top: 20, bottom: 40 })

        // --- 输入框区域 ---
        Column({ space: 16 }) {
          // 1. 账号/邮箱
          TextInput({ text: this.account, placeholder: '账号或邮箱 / Username or Email' })
            .type(InputType.Normal)
            .placeholderColor('#A1A1A6')
            .fontColor('#1D1D1F')
            .fontSize(16)
            .height(56)
            .backgroundColor('#F5F5F7')
            .borderRadius(16)
            .padding({ left: 20, right: 20 })
            .onChange((value: string) => this.account = value)

          // 2. 验证码
          Row() {
            TextInput({ text: this.verifyCode, placeholder: '验证码 / Code' })
              .type(InputType.Number)
              .maxLength(6)
              .placeholderColor('#A1A1A6')
              .fontColor('#1D1D1F')
              .fontSize(16)
              .height(56)
              .backgroundColor(Color.Transparent)
              .layoutWeight(1)
              .padding({ left: 20, right: 10 })
              .onChange((value: string) => this.verifyCode = value)

            Text(this.countdown > 0 ? `${this.countdown}s` : '获取验证码')
              .fontColor(this.countdown > 0 ? '#A1A1A6' : '#007AFF')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .padding({ right: 20, left: 10 })
              .onClick(() => {
                if (this.countdown === 0) {
                  this.sendVerifyCode();
                }
              })
          }
          .width('100%')
          .height(56)
          .backgroundColor('#F5F5F7')
          .borderRadius(16)

          // 3. 新密码
          TextInput({ text: this.newPassword, placeholder: '输入新密码 / New Password' })
            .type(InputType.Password)
            .placeholderColor('#A1A1A6')
            .fontColor('#1D1D1F')
            .fontSize(16)
            .height(56)
            .backgroundColor('#F5F5F7')
            .borderRadius(16)
            .padding({ left: 20, right: 20 })
            .onChange((value: string) => this.newPassword = value)
        }
        .width('100%')
        .margin({ bottom: 40 })

        // --- 主操作按钮 ---
        Button(this.isLoading ? "处理中..." : "确认重置 / Reset")
          .width('100%')
          .height(56)
          .backgroundColor(this.isLoading ? '#ffcfcfd2' : '#ff69a7ec') // 这里用了标准蓝以区别于登录的绿色
          .fontColor('#FFFFFF')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .borderRadius(16)
          .enabled(!this.isLoading)
          .shadow({ radius: 15, color: 'rgba(0, 122, 255, 0.2)', offsetY: 8 })
          .onClick(() => {
            this.handleResetPassword();
          })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 32, right: 32 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}