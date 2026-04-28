% Kinglet Viewer Light - Raw pixel display with FPS
% Shows both measured FPS and camera's configured frame rate

close all
close('all', 'force')
clear all
clc    

object1 = imaqfind;
object2 = instrfind;
delete(object1);
delete(object2);

% Connect to camera
[VidObj, settings, connection, UutComHandle, connection_flag] = connect;

% Read camera frame rate from detector
camera_fps = readCameraFrameRate(UutComHandle);
fprintf('Camera configured frame rate: %.2f FPS\n', camera_fps);

% Create figure
fig = figure('Name', 'Kinglet Viewer Light - Raw Data', ...
    'Position', [100, 100, 750, 580], ...
    'CloseRequestFcn', @(src, event) stopProgram(src, VidObj, UutComHandle));

% Create image object once (will update CData in loop)
ax = axes('Parent', fig, 'Position', [0.05, 0.15, 0.9, 0.80]);
im = getsnapshot(VidObj);
h_img = imshow(im, [], 'Parent', ax);
title(ax, 'Raw Pixel Data', 'FontSize', 12);
colorbar;

% Measured FPS display
fps_display = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', 'Measured FPS: --', ...
    'Position', [550, 40, 180, 25], ...
    'HorizontalAlignment', 'right', ...
    'FontSize', 11, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.1 0.4 0.1], ...
    'BackgroundColor', get(fig, 'Color'));

% Camera configured FPS display
camera_fps_display = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', sprintf('Camera FPS: %.1f', camera_fps), ...
    'Position', [550, 10, 180, 25], ...
    'HorizontalAlignment', 'right', ...
    'FontSize', 11, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.1 0.1 0.6], ...
    'BackgroundColor', get(fig, 'Color'));

% Min/Max display
stats_display = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', 'Min: -- Max: --', ...
    'Position', [10, 10, 200, 25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'ForegroundColor', [0.2 0.2 0.6], ...
    'BackgroundColor', get(fig, 'Color'));

% Refresh camera FPS button
uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', 'Refresh Camera FPS', ...
    'Position', [10, 40, 130, 25], ...
    'Callback', @(src,evt) refreshCameraFPS(UutComHandle, camera_fps_display));

% Initialize timing
last_time = tic;
fps_history = [];

% Main loop
while ishandle(fig)
    try
        % Get frame
        im = getsnapshot(VidObj);
        
        % Update image (fast - just update CData, don't recreate)
        set(h_img, 'CData', im);
        
        % Calculate measured FPS
        elapsed = toc(last_time);
        last_time = tic;
        
        if elapsed > 0
            current_fps = 1 / elapsed;
            fps_history = [fps_history, current_fps];
            if length(fps_history) > 10
                fps_history = fps_history(end-9:end);
            end
            avg_fps = mean(fps_history);
            set(fps_display, 'String', sprintf('Measured FPS: %.1f', avg_fps));
        end
        
        % Update stats (min/max)
        set(stats_display, 'String', sprintf('Min: %d  Max: %d', min(im(:)), max(im(:))));
        
        % Fast draw update
        drawnow limitrate;
        
    catch ME
        if contains(ME.message, 'read failed')
            continue;
        end
        fprintf('Error: %s\n', ME.message);
        break;
    end
end

function camera_fps = readCameraFrameRate(UutComHandle)
    % Read frame rate from camera via 'Read Parameters' command
    % Returns the camera's configured frame rate in FPS
    
    try
        Rx = pelicanDcomunication(UutComHandle, 'Read Parameters', '');
        
        % Frame time is typically in bytes 21-23 of the response (24-bit value)
        % Each clock = 25 nanoseconds
        % Frame time (seconds) = clock_count * 25e-9
        
        if size(Rx, 1) >= 23
            % Parse hex bytes to get frame time in clocks
            frame_time_hex = [Rx(23,:), Rx(22,:), Rx(21,:)];  % Big endian
            frame_time_clocks = hex2dec(frame_time_hex);
            frame_time_sec = frame_time_clocks * 25e-9;
            camera_fps = 1 / frame_time_sec;
        else
            % If response is too short, try alternative parsing
            fprintf('Read Parameters response length: %d bytes\n', size(Rx, 1));
            disp('Response:');
            disp(Rx);
            camera_fps = NaN;
        end
    catch ME
        fprintf('Error reading camera frame rate: %s\n', ME.message);
        camera_fps = NaN;
    end
end

function refreshCameraFPS(UutComHandle, display_handle)
    % Refresh the camera FPS reading
    camera_fps = readCameraFrameRate(UutComHandle);
    if ~isnan(camera_fps)
        set(display_handle, 'String', sprintf('Camera FPS: %.1f', camera_fps));
        fprintf('Camera frame rate refreshed: %.2f FPS\n', camera_fps);
    else
        set(display_handle, 'String', 'Camera FPS: Error');
    end
end

function stopProgram(fig, VidObj, UutComHandle)
    delete(fig);
    
    if ~isempty(VidObj)
        stop(VidObj);
        delete(VidObj);
    end

    if ~isempty(UutComHandle)
        fclose(UutComHandle); 
        delete(UutComHandle);
    end

    object1 = imaqfind;
    object2 = instrfind;
    delete(object1);
    delete(object2);
    
    fclose('all');
end