program filesplit;

{$APPTYPE CONSOLE}

uses
  SysUtils,
  Classes,
  Math,
  StrUtils;

function GetPartByteSize(const AFileName: string): Int64;
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    Result := FS.Size;
  finally
    FS.Free;
  end;
end;

type
  TSizeUnit = (suBytes, suKB, suMB, suGB);
  
  TSizeInfo = record
    Value: Extended;
    SizeUnit: TSizeUnit;
  end;

// Функция для сортировки файлов по номеру части
function ComparePartFiles(List: TStringList; Index1, Index2: Integer): Integer;
var
  S1, S2: string;
  Num1, Num2: Integer;
  Ext1, Ext2: string;
begin
  S1 := List[Index1];
  S2 := List[Index2];
  
  Ext1 := ExtractFileExt(S1);
  Ext2 := ExtractFileExt(S2);
  Delete(Ext1, 1, 1); // Убираем точку
  Delete(Ext2, 1, 1);

  Num1 := StrToIntDef(Ext1, 0);
  Num2 := StrToIntDef(Ext2, 0);
  Result := Num1 - Num2;
end;

// Парсинг размера из строки (например: "1.5g", "700m", "512k")
function ParseSize(const SizeStr: string): Int64;
var
  S: string;
  ValueStr: string;
  UnitStr: string;
  Value: Extended;
  Multiplier: Int64;
begin
  S := LowerCase(Trim(SizeStr));
  
  // Ищем единицу измерения
  if EndsStr('g', S) then
  begin
    UnitStr := 'g';
    ValueStr := Copy(S, 1, Length(S) - 1);
    Multiplier := 1024 * 1024 * 1024;
  end
  else if EndsStr('m', S) then
  begin
    UnitStr := 'm';
    ValueStr := Copy(S, 1, Length(S) - 1);
    Multiplier := 1024 * 1024;
  end
  else if EndsStr('k', S) then
  begin
    UnitStr := 'k';
    ValueStr := Copy(S, 1, Length(S) - 1);
    Multiplier := 1024;
  end
  else
  begin
    ValueStr := S;
    Multiplier := 1;
  end;
  
  if not TryStrToFloat(ValueStr, Value) then
    raise Exception.Create('Неверный формат размера: ' + SizeStr);
    
  Result := Round(Value * Multiplier);
end;

// Разделение файла на части по размеру
procedure SplitFileBySize(const InputFile: string; PartSize: Int64);
var
  InputStream: TFileStream;
  OutputStream: TFileStream;
  PartNumber: Integer;
  BytesRead: Int64;
  BytesToRead: Int64;
  Buffer: array[0..8191] of Byte;
  BufferSize: Integer;
  FileSize: Int64;
begin
  InputStream := TFileStream.Create(InputFile, fmOpenRead);
  try
    FileSize := InputStream.Size;
    Writeln('Размер файла: ', FileSize, ' байт (', 
            FormatFloat('0.00', FileSize / (1024 * 1024)), ' МБ)');
    
    PartNumber := 1;
    BytesRead := 0;
    
    while BytesRead < FileSize do
    begin
      BytesToRead := Min(PartSize, FileSize - BytesRead);
      
      OutputStream := TFileStream.Create(
        Format('%s.%03d', [InputFile, PartNumber]), 
        fmCreate);
      try
        while BytesToRead > 0 do
        begin
          BufferSize := Min(SizeOf(Buffer), BytesToRead);
          BufferSize := InputStream.Read(Buffer, BufferSize);
          if BufferSize = 0 then Break;
          
          OutputStream.Write(Buffer, BufferSize);
          Dec(BytesToRead, BufferSize);
          Inc(BytesRead, BufferSize);
        end;
        
        Writeln('Создана часть ', PartNumber, ': ', 
                Format('%s.%03d', [InputFile, PartNumber]), 
                ' (', OutputStream.Size, ' байт)');
      finally
        OutputStream.Free;
      end;
      
      Inc(PartNumber);
    end;
    
    Writeln('Файл успешно разделен на ', PartNumber - 1, ' частей');
  finally
    InputStream.Free;
  end;
end;

// Разделение файла на равные части
procedure SplitFileByParts(const InputFile: string; NumParts: Integer);
var
  InputStream: TFileStream;
  OutputStream: TFileStream;
  PartSize: Int64;
  FileSize: Int64;
  PartNumber: Integer;
  BytesToRead: Int64;
  Buffer: array[0..8191] of Byte;
  BufferSize: Integer;
begin
  InputStream := TFileStream.Create(InputFile, fmOpenRead);
  try
    FileSize := InputStream.Size;
    PartSize := FileSize div NumParts;
    
    Writeln('Размер файла: ', FileSize, ' байт (', 
            FormatFloat('0.00', FileSize / (1024 * 1024)), ' МБ)');
    Writeln('Размер каждой части: ', PartSize, ' байт (', 
            FormatFloat('0.00', PartSize / (1024 * 1024)), ' МБ)');
    
    for PartNumber := 1 to NumParts do
    begin
      BytesToRead := PartSize;
      if PartNumber = NumParts then
        BytesToRead := FileSize - (PartNumber - 1) * PartSize;
      
      OutputStream := TFileStream.Create(
        Format('%s.%03d', [InputFile, PartNumber]), 
        fmCreate);
      try
        while BytesToRead > 0 do
        begin
          BufferSize := Min(SizeOf(Buffer), BytesToRead);
          BufferSize := InputStream.Read(Buffer, BufferSize);
          if BufferSize = 0 then Break;
          
          OutputStream.Write(Buffer, BufferSize);
          Dec(BytesToRead, BufferSize);
        end;
        
        Writeln('Создана часть ', PartNumber, ': ', 
                Format('%s.%03d', [InputFile, PartNumber]), 
                ' (', OutputStream.Size, ' байт)');
      finally
        OutputStream.Free;
      end;
    end;
    
    Writeln('Файл успешно разделен на ', NumParts, ' частей');
  finally
    InputStream.Free;
  end;
end;

// Объединение файлов
procedure JoinFiles(const FirstPartFile: string);
var
  BaseName: string;
  BaseFileName: string;
  PartDir: string;
  PartFiles: TStringList;
  SearchRec: TSearchRec;
  I: Integer;
  PartFile: string;
  PartName: string;
  InputStream: TFileStream;
  OutputStream: TFileStream;
  Buffer: array[0..8191] of Byte;
  BufferSize: Integer;
  ExpectedSize, ActualSize: Int64;
begin
  PartDir := ExtractFilePath(FirstPartFile);
  if PartDir = '' then
    PartDir := IncludeTrailingPathDelimiter(GetCurrentDir)
  else
    PartDir := IncludeTrailingPathDelimiter(PartDir);

  BaseName := StringReplace(FirstPartFile, '.001', '', []);
  if BaseName = FirstPartFile then
    BaseName := StringReplace(FirstPartFile, '.part001', '', []);
  BaseFileName := ExtractFileName(BaseName);

  PartFiles := TStringList.Create;
  try
    if FindFirst(PartDir + BaseFileName + '.*', faAnyFile, SearchRec) = 0 then
    begin
      repeat
        if (SearchRec.Attr and faDirectory) = 0 then
        begin
          PartName := SearchRec.Name;
          if (Length(PartName) > Length(BaseFileName)) and
             (Copy(PartName, 1, Length(BaseFileName)) = BaseFileName) and
             (PartName[Length(BaseFileName) + 1] = '.') then
          begin
            PartFiles.Add(PartDir + PartName);
          end;
        end;
      until FindNext(SearchRec) <> 0;
      FindClose(SearchRec);
    end;

    if PartFiles.Count = 0 then
    begin
      Writeln('Ошибка: не найдены файлы частей для файла ', BaseName);
      Exit;
    end;

    PartFiles.CustomSort(ComparePartFiles);

    ExpectedSize := 0;
    for I := 0 to PartFiles.Count - 1 do
      ExpectedSize := ExpectedSize + GetPartByteSize(PartFiles[I]);

    OutputStream := TFileStream.Create(BaseName, fmCreate);
    try
      Writeln('Найдено ', PartFiles.Count, ' частей файла');
      Writeln('Объединение файлов в: ', BaseName);

      // Объединяем все найденные части
      for I := 0 to PartFiles.Count - 1 do
      begin
        PartFile := PartFiles[I];
        Writeln('Обработка части ', I + 1, ': ', PartFile);

        InputStream := TFileStream.Create(PartFile, fmOpenRead);
        try
          repeat
            BufferSize := InputStream.Read(Buffer, SizeOf(Buffer));
            if BufferSize > 0 then
              OutputStream.Write(Buffer, BufferSize);
          until BufferSize = 0;

          Writeln('  Скопировано: ', InputStream.Size, ' байт');
        finally
          InputStream.Free;
        end;
      end;

      ActualSize := OutputStream.Size;
      if ActualSize <> ExpectedSize then
        raise Exception.CreateFmt(
          'Размер объединённого файла (%d) не совпадает с суммой частей (%d)',
          [ActualSize, ExpectedSize]);

      Writeln('Файл успешно объединен: ', BaseName);
    finally
      OutputStream.Free;
    end;
  finally
    PartFiles.Free;
  end;
end;

// Показать справку
procedure ShowHelp;
begin
  Writeln('Использование:');
  Writeln('  Разделение по размеру:');
  Writeln('    filesplit -size <размер> <input_file>');
  Writeln('    Пример: filesplit -size 1.5g largefile.zip');
  Writeln('');
  Writeln('  Разделение по количеству частей:');
  Writeln('    filesplit -parts <число> <input_file>');
  Writeln('    Пример: filesplit -parts 5 largefile.zip');
  Writeln('');
  Writeln('  Объединение:');
  Writeln('    filesplit -join <first_part_file>');
  Writeln('    Пример: filesplit -join largefile.zip.001');
  Writeln('');
  Writeln('Поддерживаемые единицы размера: k (килобайт), m (мегабайт), g (гигабайт)');
end;

var
  SizeStr: string = '';
  PartsStr: string = '';
  JoinMode: Boolean = False;
  InputFile: string = '';
  PartSize: Int64;
  NumParts: Integer;
  I: Integer;
begin
  try
    Writeln('filesplit v1.0 - Утилита для разделения и объединения больших файлов');
    Writeln('Поддержка файлов размером более 4ГБ');
    Writeln('');
    
    // Парсинг аргументов командной строки
    I := 1;
    while I <= ParamCount do
    begin
      if ParamStr(I) = '-size' then
      begin
        Inc(I);
        if I <= ParamCount then
          SizeStr := ParamStr(I);
      end
      else if ParamStr(I) = '-parts' then
      begin
        Inc(I);
        if I <= ParamCount then
          PartsStr := ParamStr(I);
      end
      else if ParamStr(I) = '-join' then
        JoinMode := True
      else if InputFile = '' then
        InputFile := ParamStr(I);
      
      Inc(I);
    end;
    
    if InputFile = '' then
    begin
      ShowHelp;
      Exit;
    end;
    
    if JoinMode then
    begin
      // Режим объединения
      JoinFiles(InputFile);
    end
    else
    begin
      // Режим разделения
      if (SizeStr <> '') and (PartsStr <> '') then
      begin
        Writeln('Ошибка: нельзя указать одновременно -size и -parts');
        Exit;
      end;
      
      if (SizeStr = '') and (PartsStr = '') then
      begin
        Writeln('Ошибка: необходимо указать либо -size, либо -parts');
        Exit;
      end;
      
      if SizeStr <> '' then
      begin
        // Разделение по размеру
        try
          PartSize := ParseSize(SizeStr);
          SplitFileBySize(InputFile, PartSize);
        except
          on E: Exception do
          begin
            Writeln('Ошибка парсинга размера: ', E.Message);
            Exit;
          end;
        end;
      end
      else
      begin
        // Разделение по количеству частей
        if not TryStrToInt(PartsStr, NumParts) or (NumParts <= 0) then
        begin
          Writeln('Ошибка: количество частей должно быть больше 0');
          Exit;
        end;
        
        SplitFileByParts(InputFile, NumParts);
      end;
    end;
  except
    on E: Exception do
    begin
      Writeln('Ошибка: ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
