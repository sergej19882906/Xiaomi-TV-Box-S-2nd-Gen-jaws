# mpv + FFmpeg с аппаратным декодированием (V4L2 Request API)

Драйвер `meson-vdec` в нашем ядре (6.18.67-s905x4-ophub, модуль
`CONFIG_VIDEO_MESON_VDEC=m`) говорит только на **V4L2 stateless (request) API** —
это stateless-вариант, а не старый stateful m2m.

Стоковые Debian-пакеты этот API не умеют:

* mpv 0.40 из Debian — hwdec только vaapi/vdpau/nvdec/cuda/drmprime/mediacodec,
  варианта `v4l2request` нет;
* FFmpeg 7.1 из Debian — только stateful `*_v4l2m2m_decoder`, нет hwaccel
  `v4l2request`;
* Kodi 21.2 — тоже без поддержки stateless V4L2.

Поэтому здесь собираются свои бинарники:

| компонент | версия | патч |
|---|---|---|
| FFmpeg | 8.1.1 | `0001-v4l2-request.patch` + `0002-v4l2-drmprime.patch` |
| mpv | 0.41.0 | `0001-mpv-v4l2request.patch` (mpv PR #14690) |

## Происхождение патчей

* `0001-v4l2-request.patch` — реализация hwaccel `v4l2request` в FFmpeg
  (Jonas Karlman / Kwiboo, ветка `v4l2-request`), LGPL 2.1+ как сам FFmpeg.
* `0002-v4l2-drmprime.patch` — экспорт кадров V4L2 как `AVDRMFrameDescriptor`
  для нулевого копирования, LGPL 2.1+.
* `0001-mpv-v4l2request.patch` — hwdec `v4l2request` и `v4l2request-overlay`
  в mpv ( Jonas Karlman + Philip Langdale, mpv PR #14690), GPL 2+ как сам mpv.

Собранные бинарники устанавливаются в `/opt/mpv-hwaccel` и не трогают
системные библиотеки: у mpv внутри статически собранный libavcodec (FFmpeg 8),
а `libavcodec.so.61` из Debian остаётся нетронутым — Kodi продолжает
работать как раньше.

## Что делать в образе

```bash
mpv --hwdec=help            # должен быть в списке v4l2request
/opt/mpv-hwaccel/bin/ffmpeg -hide_banner -hwaccels   # должен быть v4l2request
```

Дальше — по настройке:

* обычная сессия LXQt/X11: `hwdec=v4l2request-copy` (уже прописано в
  `/etc/mpv/mpv.conf`) — декодирование в железе, кадр копируется в память;
* сессия на DRM без X11: `mpv --gpu-context=drm --hwdec=v4l2request` —
  вывод через DRM без копирования.

Реальное декодирование проверяется только на устройстве: в CI стенда нет.
