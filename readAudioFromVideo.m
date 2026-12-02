%% Extract the audio track from a .mov file and plot it
movFile = '/home/acatalano/Downloads/2026-11-25_09-50-24.mp4';   % <-- your file
saveWav = true;          % also save the audio as a .wav next to the video

% --- Read audio ---
try
    [y, fs] = audioread(movFile);
catch
    % Fallback: use ffmpeg to extract the audio to a WAV file
    [p, n] = fileparts(movFile);
    wavFile = fullfile(p, [n '_audio.wav']);
    cmd = sprintf('ffmpeg -y -loglevel error -i "%s" -vn -acodec pcm_s16le "%s"', movFile, wavFile);
    status = system(cmd);
    if status ~= 0
        error('ffmpeg failed. Install it with: sudo apt install ffmpeg');
    end
    [y, fs] = audioread(wavFile);
    saveWav = false;     % already saved by ffmpeg
end

if saveWav
    [p, n] = fileparts(movFile);
    audiowrite(fullfile(p, [n '_audio.wav']), y, fs);
end

% --- Plot ---
t = (0:size(y,1)-1) / fs;
nCh = size(y,2);

figure('Name', 'Audio track');
for ch = 1:nCh
    subplot(nCh, 1, ch);
    plot(t, y(:,ch));
    ylabel(sprintf('Ch %d', ch));
    xlim([t(1) t(end)]); grid on;
end
xlabel('Time (s)');
sgtitle(sprintf('%s  |  fs = %d Hz  |  %.1f s', movFile, fs, t(end)), 'Interpreter', 'none');