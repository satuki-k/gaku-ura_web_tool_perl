# 學裏ライブラリ
php版 (https://github.com/satuki-k/gaku-ura_web_tool)と、
ほとんど同じように動作します。データディレクトリの内容はそちらのreadmeをご確認ください。

perl版では、リクエスト処理を簡単に行えるように、%_POST、%_GET、%_SESSIONなどのパッケージ変数やヘッダー管理機能などもあります。
print関数を標準出力に使わず、header関数とecho関数を使うことで、500番代エラーを抑止できます。


設定やデータディレクトリはそのまま使えます。(/gaku-ura/data 以下及び/gaku-ura/conf/gaku-ura.conf)

基本的な使い方や設置方法は、配布サイト(http://bq.f5.si/?Page=code )やphp版の方でご確認ください。


# php版との違い
* セッションデータの保存場所をgaku-ura libで指定できます。(cgi.sessiion_dir)
* fastcgiとcgiで共通のコードを使えます。(fastcgiを自動判別。)
* メール送信で任意のメールアドレスを使用できます。(mail.user, mail.passwd, mail.smtp)
* php版よりも多いファイル数をアップロード出来る可能性が高いです。(リクエスト解析を自前で実装しているため。)


# ローカルで動作確認する方法
`docker-compose.yml`を作成し、
```
services:
  web:
    build: .
    ports:
      - "8080:80"
    volumes:
      - ./html:/var/www/html
      - ./log:/var/log/apache2
      - ./apache/000-default.conf:/etc/apache2/sites-available/000-default.conf
    restart: always

```
`docker compose up -d --build`

