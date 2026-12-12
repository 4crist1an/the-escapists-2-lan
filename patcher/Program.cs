if (args.Length != 2)
{
    Console.Error.WriteLine("Usage: patcher <original DLL> <output DLL>");
    return 2;
}

GameAssemblyPatcher.Write(args[0], args[1]);
return 0;
