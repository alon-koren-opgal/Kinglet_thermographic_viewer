function result=BPR_function_version_1(vertical_size,horizontal_size,BPR_picture,pic)
% This program performs the Bad Pixels Replacementcreates algorithm. 
%

[a_image ,  b_image]=size(pic);
[a_bad_pixels ,  b_bad_pixels]=size(BPR_picture);
if (vertical_size~=a_image)   || (horizontal_size~=b_image) || (vertical_size~=a_bad_pixels) || (horizontal_size~=b_bad_pixels)
    disp('Incorrect input dimensions in BPR_function_version_1 ');
    return;
end

% search row and column for first good pixel while P(1,1) is bad
if  BPR_picture(1,1)==0
    a=1i;
    for ii=2:1:horizontal_size
        if (BPR_picture(1,ii)==1)&&(a==1i)
            a=pic(1,ii);
        end
    end
    if a==1i
        for jj=2:1:vertical_size
            if (BPR_picture(jj,1)==1)&&(a==1i)
                a=pic(jj,1);
            end
        end
    end
    if a~=1i
        pic(1,1)=a;
    else 
        disp(' Fatal error detected in BPR_function_version_1 ');
        return;
    end
end 

% if pixel Pi in first row is bad:  P(i) = P(i-1)
% search is left to right
for ii=2:1:horizontal_size
    if BPR_picture(1,ii)==0
        pic(1,ii)=pic(1,(ii-1));
    end
end

% search row and column for first good pixel while P(end,end) is bad
if  BPR_picture(vertical_size,horizontal_size)==0
    a=1i;
    for ii=horizontal_size-1: -1 :1
        if (BPR_picture(vertical_size,ii)==1)&&(a==1i)
            a=pic(vertical_size,ii);
        end
    end
    if a==1i
        for jj=vertical_size-1: -1: 1
            if (BPR_picture(jj,horizontal_size)==1)&&(a==1i)
                a=pic(jj,horizontal_size);
            end
        end
    end
    if a~=1i
        pic(vertical_size,horizontal_size)=a;
    else 
        disp(' Fatal error detected in BPR_function_version_1 ');
        return;
    end
end 

% if pixel Pi in last row is bad:  P(i) = P(i+1)
% search is right to left
for ii=horizontal_size-1: -1 : 1
    if BPR_picture(vertical_size,ii)==0
        pic(vertical_size,ii)=pic(vertical_size,(ii+1));
    end
end

% if pixel Pi in last and first column is bad:  P(i) = P(i-1)
for jj=2:1:vertical_size
    if BPR_picture(jj,1)==0
        pic(jj,1)=pic((jj-1),1);
    end
    if BPR_picture(jj,horizontal_size)==0
        pic(jj,horizontal_size)=pic((jj-1),horizontal_size);
    end
end

% fix cluster at index 1,1
% TODO: ask Ernest why to do it
for jj=1:1:10
    for ii=1:1:10
        dd=10000.0;
        if BPR_picture(jj,ii)==0
            for k=1:1:30
                for l=1:1:30
                    if BPR_picture(k,l)~=0
                        dist=(k-jj)^2+(l-ii)^2;
                        if  dist < dd
                            dd=dist;
                            aa=pic(k,l);
                        end
                    end
                end
            end
            pic(jj,ii)=aa;
        end
    end
end

% BPR left to down
for jj=2:1:vertical_size
    for ii=2:1:(horizontal_size-1)
        if BPR_picture(jj,ii)==0
            pic(jj,ii)=(pic((jj-1),(ii-1))+pic((jj-1),ii)+pic((jj-1),(ii+1))+pic(jj,(ii-1)))./4.0;
        end
    end
end

% fix last column
% TODO: why? row 279 alredy done with it
for jj=2:1:vertical_size
    if  BPR_picture(jj,horizontal_size)==0
       % pic(jj,horizontal_size)=(pic((jj-1),horizontal_size)+pic((jj-1),(horizontal_size-1))+pic(jj,(horizontal_size-1)))./3.0;
    end
end


% BPR right to up
for jj=(vertical_size-1):-1:1
    for ii=(horizontal_size-1):-1:2
       if BPR_picture(jj,ii)==0
           pic(jj,ii)=(4.*pic(jj,ii)+pic((jj+1),(ii-1))+pic((jj+1),ii)+pic((jj+1),(ii+1))+pic(jj,(ii+1)))./8.0;
       end
    end
end

result=pic;

return;