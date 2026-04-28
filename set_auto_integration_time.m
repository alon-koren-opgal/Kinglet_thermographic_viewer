function set_auto_integration_time(VidObj, UutComHandle)
  
threshold_value = 4500;  % 6500 for NUC 2^13=8192
min_count = 10000;  % 40000    640*512=327680  327680*0.7=229376, Ernest value was 15000
max_count = 100000;  % 50000    640*512=327680  327680*0.9=294912, Ernest value was 50000
average_count = (min_count + max_count)/2;
delta_init = 0.00000012;  %  seconds
min_Tint = 0.00000012;  % sec
max_Tint = 0.065;  %seconds 0.055 for ITR
K_max = 3.6;  %0.5  4  1.5 4.5, Ernest value was 4.5
previous_delta = 0;
delta = 0;

im = getsnapshot(VidObj);

while true
    im = double(im);
    current_Tint = set_integration(VidObj, UutComHandle, 'GET_INTEGRATION');
    im_max = max(im(:));
    delta_max = 0.1 * current_Tint;            % 0.5;   0.25  0.2

    if im_max == 0
        error(' Error: Blank image');
    end

    %Count how many pixels are above the threshold
    pixels_above_threshold = (im > threshold_value);
    N = sum(pixels_above_threshold(:));

    if N == 0
        if current_Tint < max_Tint
            if previous_delta > 0
                delta = min(K_max * previous_delta, delta_max);
                Tint = min(current_Tint + delta, max_Tint);
            else %If N == 0 and previous_delta < 0 the image is dark and Tint is increased by K_max * delta_init.
                delta = min(K_max * delta_init, delta_max);
                Tint = min(current_Tint + delta, max_Tint);
            end
        else %If N == 0 and current Tint >= max_Tint the image is dark but Tint can't be increased any further.
            Tint=max_Tint;
            break
        end

    elseif N <= min_count
        if current_Tint < max_Tint
            if previous_delta > 0
                K = min(average_count / N, K_max);
                delta = min(K * previous_delta, delta_max);
                Tint = min(current_Tint + delta, max_Tint);
            else %If N <= min_count and previous_delta < 0 the image is dark and Tint is increased by delta_init.
                delta = delta_init;
                Tint = min(current_Tint + delta, max_Tint);
            end
        else %If N <= min_count and current Tint >= max_Tint the image is dark but Tint can't be increased any further.
            Tint = min(current_Tint, max_Tint);
            break
        end

    elseif N <= max_count %If min_count < N <= max_count the integration time is optimized.
        Tint = min(current_Tint, max_Tint);
        break

    elseif N > max_count
        if current_Tint >= min_Tint
            if previous_delta < 0
                K = min(N/average_count, K_max);
                delta = max(K*previous_delta, -delta_max);
                Tint = max(current_Tint + delta, min_Tint);
            else %If N > max_count and previous_delta >= 0 the image is bright and Tint is decreased by -delta_init.
                delta = max(-delta_init, -delta_max);
                Tint = max(current_Tint + delta, min_Tint);
            end
        else %If N > max_count and current Tint < min_Tint the image is bright but Tint can't be decreased any further.
            Tint = min_Tint;
            break;
        end
    end
    % Set updated Tint    
    Rx=pelicanDcomunication(UutComHandle ,'Tint',Tint);
    error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str,'FFFF')
        Rx=pelicanDcomunication(UutComHandle ,'Operational', Tint);
        error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
        if strcmp(error_str,'FFFF')
            error('Detector integration time set failed');
        end
    end    

    for i = 1:4
        im = getsnapshot(VidObj); 
    end
    previous_delta = delta;
end

%When the loop breaks Tint is set to its final value
Rx=pelicanDcomunication(UutComHandle ,'Tint',Tint);
error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
if strcmp(error_str,'FFFF')
    Rx=pelicanDcomunication(UutComHandle ,'Operational', Tint);
    error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str,'FFFF')
        error('Detector integration time set failed');
    end
end
 