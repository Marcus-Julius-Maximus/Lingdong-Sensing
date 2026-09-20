import { router, promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';

// 使用 Object 替换 any，解决严格模式报错
interface BaseResponse {
  code: number;
  msg: string;
  data?: Record<string, Object> | null;
}

@Entry
@Component
struct LoginPage {
  @State isRegister: boolean = false;

  // 登录态变量
  @State account: string = '';

  // 注册态变量 (强制要求双项)
  @State regUsername: string = '';
  @State regEmail: string = '';

  // 公共变量
  @State password: string = '';
  @State verifyCode: string = '';
  @State countdown: number = 0;
  @State isLoading: boolean = false;
  @State timerId: number = -1;

  private serverUrl: string = '';

  // --- 发送验证码逻辑 ---
  async sendVerifyCode() {
    // 智能判断目标：注册发给 regEmail，登录发给 account
    let targetAccount = this.isRegister ? this.regEmail : this.account;

    if (!targetAccount) {
      promptAction.showToast({ message: this.isRegister ? '请先输入注册邮箱' : '请先输入账号或邮箱' });
      return;
    }

    this.countdown = 60;
    this.timerId = setInterval(() => {
      if (this.countdown > 0) {
        this.countdown--;
      } else {
        clearInterval(this.timerId);
      }
    }, 1000);

    let httpRequest = http.createHttp();
    try {
      let response = await httpRequest.request(
        this.serverUrl + 'send_code.php',
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: { "account": targetAccount },
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as BaseResponse;
      if (resData.code !== 200) {
        promptAction.showToast({ message: resData.msg || '发送失败' });
        this.countdown = 0;
        clearInterval(this.timerId);
      } else {
        promptAction.showToast({ message: '验证码已发送，请查收' });
      }
    } catch (err) {
      promptAction.showToast({ message: '网络错误，发送失败' });
      this.countdown = 0;
      clearInterval(this.timerId);
    } finally {
      httpRequest.destroy();
    }
  }

  // --- 核心认证逻辑 (注册与登录合并处理 Token) ---
  async handleAuth() {
    let targetApi = '';
    let requestData: Record<string, string> = {};

    // 1. 组装请求数据与拦截校验
    if (this.isRegister) {
      if (!this.regUsername || !this.regEmail || !this.password || !this.verifyCode) {
        promptAction.showToast({ message: '请完善所有注册信息', bottom: 80 });
        return;
      }
      targetApi = 'register.php';
      requestData = {
        "username": this.regUsername,
        "email": this.regEmail,
        "password": this.password,
        "code": this.verifyCode
      };
    } else {
      if (!this.account || !this.password || !this.verifyCode) {
        promptAction.showToast({ message: '账号、密码和验证码不能为空', bottom: 80 });
        return;
      }
      targetApi = 'login.php';
      requestData = {
        "account": this.account,
        "password": this.password,
        "code": this.verifyCode
      };
    }

    this.isLoading = true;
    let httpRequest = http.createHttp();

    try {
      let response = await httpRequest.request(
        this.serverUrl + targetApi,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: requestData,
          expectDataType: http.HttpDataType.OBJECT
        }
      );

      let resData = response.result as BaseResponse;

      if (resData.code === 200) {
        promptAction.showToast({ message: this.isRegister ? '注册成功，正在进入...' : '登录成功' });

        // 核心优化：不论注册还是登录，后端都会返回 Token。直接存库起飞！
        let pref = await preferences.getPreferences(getContext(this), 'user_store');
        await pref.put('token', (resData.data?.token as string) || '');
        if (resData.data?.nickname) {
          await pref.put('name', resData.data?.nickname as string);
        }
        await pref.flush();

        router.replaceUrl({ url: 'pages/Index' });

      } else {
        promptAction.showToast({ message: resData.msg || '请求失败' });
      }

    } catch (err) {
      promptAction.showToast({ message: '网络请求无响应，请检查' });
    } finally {
      this.isLoading = false;
      httpRequest.destroy();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Circle().width(350).height(350).fill('#F0F5FF').position({ x: '30%', y: '-10%' }).blur(80)
      Circle().width(250).height(250).fill('#F5EFFF').position({ x: '-20%', y: '15%' }).blur(80)

      Column() {
        // --- 顶部标题区 ---
        Column() {
          Text(this.isRegister ? '创建账户' : '欢迎回来')
            .fontSize(32)
            .fontWeight(800)
            .fontFamily('sans-serif')
            .fontColor('#1D1D1F')
            .margin({ bottom: 10 })
            .letterSpacing(0.5)

          Text(this.isRegister ? '注册以开始管理您的宠物专属档案' : '登录以继续追踪宠物的健康与轨迹')
            .fontSize(15)
            .fontColor('#86868B')
            .lineHeight(22)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .margin({ top: 90, bottom: 50 })

        // --- 动态输入框区域 ---
        Column({ space: 16 }) {

          if (this.isRegister) {
            // 注册特供：需要用户名和邮箱
            TextInput({ text: this.regUsername, placeholder: '设置专属用户名 / Username' })
              .type(InputType.Normal)
              .placeholderColor('#A1A1A6')
              .fontColor('#1D1D1F')
              .fontSize(16)
              .height(56)
              .backgroundColor('#F5F5F7')
              .borderRadius(16)
              .padding({ left: 20, right: 20 })
              .onChange((value: string) => this.regUsername = value)

            TextInput({ text: this.regEmail, placeholder: '输入真实邮箱 / Email' })
              .type(InputType.Email)
              .placeholderColor('#A1A1A6')
              .fontColor('#1D1D1F')
              .fontSize(16)
              .height(56)
              .backgroundColor('#F5F5F7')
              .borderRadius(16)
              .padding({ left: 20, right: 20 })
              .onChange((value: string) => this.regEmail = value)
          } else {
            // 登录特供：仅需一个账号框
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
          }

          // 密码是通用的
          TextInput({ text: this.password, placeholder: '密码 / Password' })
            .type(InputType.Password)
            .placeholderColor('#A1A1A6')
            .fontColor('#1D1D1F')
            .fontSize(16)
            .height(56)
            .backgroundColor('#F5F5F7')
            .borderRadius(16)
            .padding({ left: 20, right: 20 })
            .onChange((value: string) => this.password = value)

          // 验证码也是通用的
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

          if (!this.isRegister) {
            Row() {
              Text('忘记密码？')
                .fontColor('#007AFF')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .onClick(() => {
                  router.pushUrl({ url: 'pages/ForgetPassword' });
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.End)
            .padding({ right: 5, top: -4 })
          }
        }
        .width('100%')
        .margin({ bottom: 40 })

        Button(this.isLoading ? "请稍候..." : (this.isRegister ? "立即注册 / Sign Up" : "登录 / Sign In"))
          .width('100%')
          .height(56)
          .backgroundColor(this.isLoading ? '#ffcfcfd2' : '#acd598')
          .fontColor('#FFFFFF')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .borderRadius(16)
          .enabled(!this.isLoading)
          .shadow({ radius: 15, color: 'rgba(29, 29, 31, 0.2)', offsetY: 8 })
          .onClick(() => {
            this.handleAuth();
          })

        Blank()

        Row() {
          Text(this.isRegister ? '已有账号？ ' : '还没账号？ ')
            .fontColor('#86868B')
            .fontSize(14)
          Text(this.isRegister ? '立即登录' : '创建账号')
            .fontColor('#007AFF')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              // 切换模式时清理残存的数据和倒计时
              this.isRegister = !this.isRegister;
              this.password = '';
              this.verifyCode = '';
              this.countdown = 0;
              clearInterval(this.timerId);
            })
        }
        .margin({ bottom: 40 })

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