// Runs smoke.qml on Qt Quick's software backend: the decrypt logo must start,
// draw, reach its end, hold its last frame without asking for more frames,
// and an unknown effect must not start.
// Usage: ttfx-qml-smoke <qml import dir> <smoke.qml> [screenshot.png]

#include <QElapsedTimer>
#include <QEventLoop>
#include <QGuiApplication>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QTimer>
#include <QUrl>

#include <cstdio>

int main(int argc, char **argv)
{
  if (argc < 3)
    return 2;
  QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
  QGuiApplication app(argc, argv);
  QQmlApplicationEngine engine;
  engine.addImportPath(QString::fromLocal8Bit(argv[1]));
  engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[2])));
  auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  QObject *logo = window ? window->findChild<QObject *>("logo") : nullptr;
  QObject *settled = window ? window->findChild<QObject *>("settled") : nullptr;
  QObject *unknown = window ? window->findChild<QObject *>("unknown") : nullptr;
  if (!logo || !settled || !unknown) {
    std::fprintf(stderr, "smoke: scene did not load\n");
    return 1;
  }

  int frames = 0;
  QObject::connect(window, &QQuickWindow::frameSwapped, [&] { frames++; });
  QElapsedTimer clock;
  clock.start();
  QEventLoop loop;
  QObject::connect(logo, SIGNAL(finished()), &loop, SLOT(quit()));
  QTimer::singleShot(30000, &loop, &QEventLoop::quit);
  if (!logo->property("complete").toBool())
    loop.exec();
  const qint64 playMs = clock.elapsed();
  const int playFrames = frames;

  // Once complete, the item asks for no more frames.
  QTimer::singleShot(500, &loop, &QEventLoop::quit);
  loop.exec();
  const int idleFrames = frames - playFrames;

  const QImage image = window->grabWindow();
  const QRgb empty = image.pixel(0, 0);
  // Top-left pixel inside the logo's bounding rect (cell 0,0 is empty space):
  // must show the window color through transparency, never an opaque box.
  const QRgb insideLogoCorner = image.pixel(60, 145);
  const bool transparentOk = insideLogoCorner == empty;
  int lit = 0;
  int warmOrange = 0;
  for (int y = 0; y < image.height(); y += 3)
    for (int x = 0; x < image.width(); x += 3) {
      const QRgb px = image.pixel(x, y);
      if (px != empty) {
        lit++;
        if (qRed(px) > qGreen(px) && qGreen(px) > qBlue(px))
          warmOrange++;
      }
    }
  if (argc > 3)
    image.save(QString::fromLocal8Bit(argv[3]));

  const bool ok = logo->property("ready").toBool() && logo->property("complete").toBool() &&
                  settled->property("ready").toBool() && settled->property("complete").toBool() &&
                  !unknown->property("ready").toBool() && transparentOk && lit > 100 && warmOrange > 100 &&
                  idleFrames < 5;

  // Verify wrong-password red reaction holds the completed wordmark in red
  // even when switching back to Loop (never cuts off or resets mid-shake).
  QMetaObject::invokeMethod(logo, "triggerError");
  logo->setProperty("mode", 0); // TtfxLogo::Loop
  QEventLoop errLoop;
  QTimer::singleShot(150, &errLoop, &QEventLoop::quit);
  errLoop.exec();
  const QImage errImage = window->grabWindow();
  int redSamples = 0;
  for (int y = 0; y < errImage.height(); y += 3)
    for (int x = 0; x < errImage.width(); x += 3) {
      const QRgb px = errImage.pixel(x, y);
      if (px != empty && qRed(px) > 180 && qGreen(px) < 100)
        redSamples++;
    }
  const bool errOk = redSamples > 5000;

  // Verify Settled -> Reverse plays backwards from the settled frame to blank.
  settled->setProperty("visible", true);
  settled->setProperty("reverseDuration", 150);
  QEventLoop revLoop;
  QObject::connect(settled, SIGNAL(finished()), &revLoop, SLOT(quit()));
  QTimer::singleShot(3000, &revLoop, &QEventLoop::quit);
  settled->setProperty("mode", 2); // TtfxLogo::Reverse
  if (!settled->property("complete").toBool())
    revLoop.exec();
  const bool revOk = settled->property("complete").toBool();

  std::printf("ready=%d complete=%d settledReady=%d settledComplete=%d transparentOk=%d errOk=%d redSamples=%d revOk=%d unknownReady=%d playMs=%lld playFrames=%d idleFrames=%d litSamples=%d warmOrange=%d\n",
              logo->property("ready").toBool(), logo->property("complete").toBool(),
              settled->property("ready").toBool(), settled->property("complete").toBool(),
              transparentOk, errOk, redSamples, revOk,
              unknown->property("ready").toBool(), static_cast<long long>(playMs), playFrames, idleFrames, lit, warmOrange);
  return (ok && errOk && revOk) ? 0 : 1;
}
