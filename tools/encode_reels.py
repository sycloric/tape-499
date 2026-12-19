"""Кадры reels.gd при 24 fps + оригинальный звук. Аргументы: папка кадров, папка с исходными OGV."""
import subprocess,sys
from pathlib import Path
import imageio_ffmpeg
ff=imageio_ffmpeg.get_ffmpeg_exe()
for name,length in [('boss_concierge',7),('boss_rift',7),('zone',5)]:
    frames=Path(sys.argv[1])
    audio=Path(sys.argv[2])/(name+'.ogv')
    assert all((frames/(name+('%03d.png'%i))).exists() for i in range(length*24))
    cmd=[ff,'-loglevel','error','-y','-framerate','24','-i',str(frames/(name+'%03d.png')),'-i',str(audio),'-map','0:v','-map','1:a','-vf',f'scale=960:720:flags=lanczos,setsar=1,fade=in:d=0.33,fade=out:st={length-.36}:d=.33'.replace('d=.33','d=0.33'),'-pix_fmt','yuv420p','-c:v','libtheora','-q:v','8','-c:a','copy',str(Path(__file__).resolve().parents[1]/'assets/cutscenes'/(name+'.ogv'))]
    subprocess.run(cmd,check=True)
    print(name,'OK')
