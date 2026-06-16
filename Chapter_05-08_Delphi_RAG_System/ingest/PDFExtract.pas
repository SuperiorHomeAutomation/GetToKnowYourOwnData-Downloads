{ ---------------------------------------------------------------------------
  Get to Know Your Own Data — Chapter 6 ingestion pipeline
  PDFExtract.pas — clean-room Delphi binding to Google's PDFium DLL.

  This unit calls pdfium.dll directly (no third-party Delphi wrapper). The
  PDFium library is the same PDF engine Google Chrome uses; it is open
  source under a BSD-style license and may be redistributed freely.

  Download Windows x64 pdfium.dll from:
      https://github.com/bblanchon/pdfium-binaries/releases
  Place it next to the compiled executable.

  Copyright 2026 Parmod K. Gandhi / Superior Home Automation Corp.
  Licensed under the Apache License, Version 2.0.
  --------------------------------------------------------------------------- }

unit PDFExtract;

interface

uses
  System.SysUtils;

{ Returns the plain text of every page in a PDF, separated by blank lines.
  Raises an exception if PDFium cannot open the document (wrong password,
  malformed file, or DLL not loadable). }
function ExtractPDFText(const FilePath: string; const Password: string = ''): string;

implementation

const
  PDFIUM_DLL = 'pdfium.dll';

type
  FPDF_DOCUMENT = Pointer;
  FPDF_PAGE     = Pointer;
  FPDF_TEXTPAGE = Pointer;

{ PDFium C API — see public/fpdfview.h and public/fpdf_text.h in the
  pdfium source tree at https://pdfium.googlesource.com/pdfium/. }
procedure FPDF_InitLibrary; cdecl; external PDFIUM_DLL;
procedure FPDF_DestroyLibrary; cdecl; external PDFIUM_DLL;
function  FPDF_GetLastError: LongWord; cdecl; external PDFIUM_DLL;
function  FPDF_LoadDocument(const FilePath: PAnsiChar; const Password: PAnsiChar): FPDF_DOCUMENT; cdecl; external PDFIUM_DLL;
procedure FPDF_CloseDocument(Doc: FPDF_DOCUMENT); cdecl; external PDFIUM_DLL;
function  FPDF_GetPageCount(Doc: FPDF_DOCUMENT): Integer; cdecl; external PDFIUM_DLL;
function  FPDF_LoadPage(Doc: FPDF_DOCUMENT; PageIndex: Integer): FPDF_PAGE; cdecl; external PDFIUM_DLL;
procedure FPDF_ClosePage(Page: FPDF_PAGE); cdecl; external PDFIUM_DLL;
function  FPDFText_LoadPage(Page: FPDF_PAGE): FPDF_TEXTPAGE; cdecl; external PDFIUM_DLL;
procedure FPDFText_ClosePage(TextPage: FPDF_TEXTPAGE); cdecl; external PDFIUM_DLL;
function  FPDFText_CountChars(TextPage: FPDF_TEXTPAGE): Integer; cdecl; external PDFIUM_DLL;
function  FPDFText_GetText(TextPage: FPDF_TEXTPAGE; StartIndex, Count: Integer;
                           Buffer: PWideChar): Integer; cdecl; external PDFIUM_DLL;

function ExtractPDFText(const FilePath: string; const Password: string): string;
var
  Doc:       FPDF_DOCUMENT;
  Page:      FPDF_PAGE;
  TextPage:  FPDF_TEXTPAGE;
  PageCount: Integer;
  i:         Integer;
  CharCount: Integer;
  Buffer:    PWideChar;
  Copied:    Integer;
  PathUTF8:  UTF8String;
  PassUTF8:  UTF8String;
  PageText:  string;
begin
  Result   := '';
  PathUTF8 := UTF8String(FilePath);
  PassUTF8 := UTF8String(Password);

  Doc := FPDF_LoadDocument(
           PAnsiChar(PathUTF8),
           PAnsiChar(PassUTF8));
  if Doc = nil then
    raise Exception.CreateFmt(
      'PDFium could not open "%s" (error %d)',
      [FilePath, FPDF_GetLastError]);

  try
    PageCount := FPDF_GetPageCount(Doc);
    if PageCount <= 0 then Exit;

    for i := 0 to PageCount - 1 do
    begin
      Page := FPDF_LoadPage(Doc, i);
      if Page = nil then
        raise Exception.CreateFmt(
          'PDFium failed to load page %d (error %d)',
          [i, FPDF_GetLastError]);
      try
        TextPage := FPDFText_LoadPage(Page);
        if TextPage = nil then
          raise Exception.CreateFmt(
            'PDFium failed to load text for page %d (error %d)',
            [i, FPDF_GetLastError]);
        try
          CharCount := FPDFText_CountChars(TextPage);
          if CharCount > 0 then
          begin
            GetMem(Buffer, SizeOf(WideChar) * (CharCount + 1));
            try
              Copied := FPDFText_GetText(TextPage, 0, CharCount, Buffer);
              if Copied > 0 then
                SetString(PageText, Buffer, Copied - 1) // strip trailing #0
              else
                PageText := '';
            finally
              FreeMem(Buffer);
            end;
          end
          else
            PageText := '';
        finally
          FPDFText_ClosePage(TextPage);
        end;

        if Result <> '' then
          Result := Result + sLineBreak + sLineBreak;
        Result := Result + PageText;
      finally
        FPDF_ClosePage(Page);
      end;
    end;
  finally
    FPDF_CloseDocument(Doc);
  end;
end;

initialization
  FPDF_InitLibrary;

finalization
  FPDF_DestroyLibrary;

end.
